--!strict
--[[
GameplayOverlay - coordinated client HUD and panels for the pre-model launch
systems: compact top-right status strip (rank/marks, hold, hunger, hull/bilge,
anchor, heading), contextual station/salvage/refit prompts, compact non-modal
galley cooker prompt (E place / 30s cook / E claim) with held raw fish
selection, galley food (cooked/eating) panel, refit counter modal, salvage
progress, monster indicator, notices/toasts, pre-departure readiness panel and
voyage debrief modal. Parchment / dark wood / brass styling matches the
existing menu theme; no contract tracker.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

-- IgnoreGuiInset=true draws at raw screen coordinates while AbsolutePosition /
-- pointer hit-testing subtracts the Roblox topbar inset. Offset top-anchored
-- controls down by the inset so they render below the topbar and stay clickable.
local TOP_BAR_INSET = 0
pcall(function()
	local inset = GuiService:GetGuiInset()
	TOP_BAR_INSET = math.clamp((inset and inset.Y) or 0, 0, 200)
end)

local GameplayOverlay = {}
GameplayOverlay.__index = GameplayOverlay

local function requireSibling(name: string): any
	local ok, mod = pcall(function()
		if script == nil or script.Parent == nil then
			return nil
		end
		return script.Parent:FindFirstChild(name)
	end)
	if ok and mod ~= nil then
		local okReq, result = pcall(require, mod)
		if okReq then
			return result
		end
	end
	return nil
end

local HeldFishControllerModule = requireSibling("HeldFishController")
local CookerVisualControllerModule = requireSibling("CookerVisualController")

local function requireShared(name: string): any
	local ok, mod = pcall(function()
		if script == nil or script.Parent == nil or script.Parent.Parent == nil then
			return nil
		end
		local shared = script.Parent.Parent:FindFirstChild("GameplayShared")
		if shared == nil then
			return nil
		end
		return shared:FindFirstChild(name)
	end)
	if ok and mod ~= nil then
		local okReq, result = pcall(require, mod)
		if okReq then
			return result
		end
	end
	return nil
end

local ShipConditionRules = requireShared("ShipConditionRules")

local COOKER_REJECT_TEXT = {
	NotAtSea = "You can only cook while underway at sea.",
	TooFar = "Move closer to the galley cooker.",
	CookerBusy = "The galley cooker is already in use.",
	FishNotFound = "That fish is no longer in your catch.",
	NotOwner = "That fish belongs to another crew member.",
	NotReady = "Still cooking — wait for it to finish.",
	InvalidCook = "That cook request was invalid.",
	InventoryFull = "Your cooked fish storage is full.",
	RateLimited = "Too fast — try again in a moment.",
	StaleCook = "That cook is no longer on the cooker.",
}

local PAL = {
	Parchment = Color3.fromRGB(216, 200, 164),
	ParchmentShadow = Color3.fromRGB(143, 124, 91),
	ParchmentDark = Color3.fromRGB(180, 160, 124),
	Ink = Color3.fromRGB(41, 34, 27),
	Muted = Color3.fromRGB(91, 76, 56),
	DarkWood = Color3.fromRGB(36, 27, 24),
	WoodLight = Color3.fromRGB(73, 51, 41),
	Brass = Color3.fromRGB(201, 158, 82),
	Gold = Color3.fromRGB(214, 179, 108),
	AgedGold = Color3.fromRGB(154, 112, 47),
	Amber = Color3.fromRGB(217, 154, 59),
	Red = Color3.fromRGB(200, 58, 50),
	Teal = Color3.fromRGB(16, 43, 49),
	Green = Color3.fromRGB(128, 168, 118),
}

local function addCorner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function addStroke(parent: Instance, color: Color3, thickness: number)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Parent = parent
end

local function makeFrame(parent: Instance, name: string, pos: UDim2, size: UDim2, color: Color3?, transparency: number?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Position = pos
	f.Size = size
	f.BackgroundColor3 = color or PAL.DarkWood
	f.BackgroundTransparency = transparency or 0.06
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

local function makeLabel(parent: Instance, name: string, text: string, pos: UDim2, size: UDim2, textSize: number, color: Color3, align: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.BorderSizePixel = 0
	l.Position = pos
	l.Size = size
	l.Font = Enum.Font.Garamond
	l.TextSize = textSize
	l.TextColor3 = color
	l.TextXAlignment = align or Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Center
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.Text = text
	l.Parent = parent
	return l
end

local function makeButton(parent: Instance, name: string, text: string, pos: UDim2, size: UDim2, textSize: number?, accent: boolean?): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Position = pos
	b.Size = size
	b.BackgroundColor3 = if accent == true then PAL.Brass else PAL.Parchment
	b.BackgroundTransparency = 0.02
	b.BorderSizePixel = 0
	b.AutoButtonColor = true
	b.Font = Enum.Font.Garamond
	b.TextSize = textSize or 12
	b.TextColor3 = if accent == true then PAL.DarkWood else PAL.Ink
	b.TextWrapped = true
	b.Text = text
	b.Parent = parent
	addCorner(b, 5)
	addStroke(b, PAL.AgedGold, 1.0)
	return b
end

local function makeModal(parent: Instance, name: string, size: Vector2): (Frame, UIScale)
	local f = makeFrame(parent, name, UDim2.new(0.5, 0, 0.5, 0), UDim2.new(0, size.X, 0, size.Y), PAL.DarkWood, 0.03)
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Visible = false
	addCorner(f, 12)
	addStroke(f, PAL.Brass, 2)
	local scale = Instance.new("UIScale")
	scale.Name = "Scale"
	scale.Parent = f
	return f, scale
end

local function makeParchmentBody(modal: Frame, margin: number?): Frame
	local m = margin or 7
	local body = makeFrame(modal, "Parchment", UDim2.new(0, m, 0, m), UDim2.new(1, -m * 2, 1, -m * 2), PAL.Parchment, 0)
	addCorner(body, 8)
	addStroke(body, PAL.AgedGold, 1.4)
	return body
end

local function makeBar(parent: Instance, name: string, pos: UDim2, size: UDim2, fillColor: Color3): (Frame, Frame)
	local track = makeFrame(parent, name, pos, size, PAL.WoodLight, 0.05)
	track.BorderSizePixel = 0
	addCorner(track, 3)
	local fill = makeFrame(track, name .. "Fill", UDim2.new(0, 0, 0, 0), UDim2.fromScale(1, 1), fillColor, 0)
	fill.BorderSizePixel = 0
	addCorner(fill, 3)
	return track, fill
end

function GameplayOverlay.new(player: Player, playerGui: PlayerGui, remotes: any, coordinator: any, shared: any)
	local self = setmetatable({}, GameplayOverlay)
	self.Player = player
	self.PlayerGui = playerGui
	self.Remotes = remotes or {}
	self.Coordinator = coordinator
	self.Shared = shared
	self.Math = shared and shared.NavigationMath or nil
	self.Hooks = { OpenChart = nil }
	self.PendingToast = nil
	self.State = {
		Profile = nil,
		Hunger = 100,
		Cargo = { UsedUnits = 0, MaxUnits = 100, EstimatedMarks = 0, Items = {} },
		Inventory = { Raw = {}, Cooked = {} },
		Condition = { HullHealth = 100, BilgeWater = 0, Leaks = {}, Critical = false },
		Anchor = "Raised",
		Phase = tostring(Workspace:GetAttribute("TT_VoyagePhase") or "AwaitingValidatedPlayers"),
		Monster = { Active = false, Id = nil, Phase = "Dormant", Health = 0, MaxHealth = 0, Vulnerable = false, Outcome = nil, AttackSide = nil, Objective = nil },
		Trap = {
			State = "Unavailable",
			PortChainReady = false,
			StarboardChainReady = false,
			TensionProgress = 0,
			HoldRemaining = 80,
			LureExpiresAt = 0,
			MonsterId = nil,
			LastFailure = nil,
		},
		HatchesSecured = false,
		Cooking = nil,
		Refit = nil,
		Search = nil,
		ToastUntil = 0,
		Debrief = nil,
		LastStationId = nil,
		LastStationKind = nil,
		LastCritical = false,
		LastLeakSignature = "",
		LastBilgeBand = "Dry",
		CookerNearest = false,
	}
	self.PromptButtons = {}
	self.RefitRows = {}
	self.UpdateAccum = 0
	self.PromptAccum = 0
	self.CookerAccum = 0
	self.CookerActionPendingUntil = 0
	self.EKeyDown = false
	self.InputConnections = {}
	self.CookingStateReceived = false
	self.CookingStateRetries = 0
	self.CookingStateNextRequestAt = 0
	self.CookingStateRetryDelay = 4
	self.HeldFish = nil
	self.CookerVisual = nil

	local gui = Instance.new("ScreenGui")
	gui.Name = "GameplayOverlayGui"
	gui.DisplayOrder = 34
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	self.Gui = gui

	self:_buildStatusStrip(gui)
	self:_buildToast(gui)
	self:_buildMonsterHud(gui)
	self:_buildStationPrompt(gui)
	self:_buildSalvageProgress(gui)
	self:_buildCookingPanel(gui)
	self:_buildCookerPrompt(gui)
	self:_buildRefitPanel(gui)
	self:_buildDebriefPanel(gui)
	self:_buildReadinessPanel(gui)
	self:_buildAtlasPanel(gui)
	self:_buildShipSystemsPanel(gui)
	self:_connectRemotes()
	self:_connectInput()
	self:_sendCookingStateRequest()
	if HeldFishControllerModule ~= nil then
		self.HeldFish = HeldFishControllerModule.new(player, playerGui, {
			GetRawFish = function()
				return if self.State.Inventory ~= nil and type(self.State.Inventory.Raw) == "table" then self.State.Inventory.Raw else {}
			end,
			IsNearCooker = function()
				return self.State.CookerNearest == true and not self:_isCookerBlocked()
			end,
			IsCookerBusy = function()
				local cooking = self.State.Cooking
				if type(cooking) ~= "table" then
					return false
				end
				local state = tostring(cooking.State or "")
				return state == "Cooking" or state == "Ready"
			end,
			OnSelectionChanged = function()
				self:_updateCookerPrompt()
			end,
		})
	end
	if CookerVisualControllerModule ~= nil then
		self.CookerVisual = CookerVisualControllerModule.new(player, playerGui, {
			GetCookingState = function()
				return self.State.Cooking
			end,
		})
	end
	if self.HeldFish ~= nil then
		pcall(function()
			self.HeldFish:Update()
		end)
	end
	self:_updateCookerPrompt()
	return self
end

-- Status strip -----------------------------------------------------------------
function GameplayOverlay:_buildStatusStrip(gui: ScreenGui)
	local strip = makeFrame(gui, "VoyageStatus", UDim2.new(1, -12, 0, 12 + TOP_BAR_INSET), UDim2.new(0, 248, 0, 120), PAL.DarkWood, 0.08)
	strip.AnchorPoint = Vector2.new(1, 0)
	addCorner(strip, 10)
	addStroke(strip, PAL.Brass, 1.5)
	self.StatusStrip = strip
	local scale = Instance.new("UIScale")
	scale.Name = "Scale"
	scale.Parent = strip
	self.StatusScale = scale
	self.ProfileLabel = makeLabel(strip, "ProfileLabel", "RANK 1  ·  0 MARKS", UDim2.new(0, 10, 0, 4), UDim2.new(1, -20, 0, 18), 13, PAL.Gold)
	self.HoldLabel = makeLabel(strip, "HoldLabel", "HOLD 0/100  ·  EST. 0 MARKS", UDim2.new(0, 10, 0, 21), UDim2.new(1, -20, 0, 16), 11, PAL.Parchment)
	local hungerLabel = makeLabel(strip, "HungerLabel", "HUNGER 100", UDim2.new(0, 10, 0, 38), UDim2.new(1, -20, 0, 14), 10, PAL.Parchment)
	self.HungerLabel = hungerLabel
	local hTrack, hFill = makeBar(strip, "HungerBar", UDim2.new(0, 10, 0, 53), UDim2.new(1, -20, 0, 7), PAL.Amber)
	self.HungerFill = hFill
	self.ShipLabel = makeLabel(strip, "ShipLabel", "HULL 100 · BILGE 0 · ANCHOR RAISED", UDim2.new(0, 10, 0, 62), UDim2.new(1, -20, 0, 16), 10, PAL.Parchment)
	self.WeatherLabel = makeLabel(strip, "WeatherLabel", "WX CALM · SEA ROUGH", UDim2.new(0, 10, 0, 80), UDim2.new(1, -20, 0, 14), 10, PAL.Parchment)
	self.CrewLabel = makeLabel(strip, "CrewLabel", "CREW 1/4 · STATIONS NONE", UDim2.new(0, 10, 0, 98), UDim2.new(1, -20, 0, 14), 10, PAL.Parchment)
end

function GameplayOverlay:_refreshStatus()
	local profile = self.State.Profile
	local marks = if profile ~= nil and profile.Marks ~= nil then tonumber(profile.Marks) or 0 else tonumber(self.Player:GetAttribute("Marks")) or 0
	local rank = if profile ~= nil and profile.CaptainRank ~= nil then tonumber(profile.CaptainRank) or 1 else tonumber(self.Player:GetAttribute("CaptainRank")) or 1
	self.ProfileLabel.Text = string.format("RANK %d  ·  %d MARKS", math.floor(rank), math.floor(marks))
	local cargo = self.State.Cargo or {}
	local used = math.floor(tonumber(cargo.UsedUnits) or 0)
	local maxU = math.floor(tonumber(cargo.MaxUnits) or 100)
	local est = math.floor(tonumber(cargo.EstimatedMarks) or 0)
	self.HoldLabel.Text = string.format("HOLD %d/%d  ·  EST. %d MARKS", used, maxU, est)
	local hunger = math.clamp(tonumber(self.State.Hunger) or 100, 0, 100)
	self.HungerLabel.Text = string.format("HUNGER %d", math.floor(hunger + 0.5))
	self.HungerFill.Size = UDim2.fromScale(math.max(0.02, hunger / 100), 1)
	self.HungerFill.BackgroundColor3 = if hunger < 25 then PAL.Red elseif hunger < 50 then PAL.Amber else PAL.Green
	local cond = self.State.Condition or {}
	local hull = math.floor(tonumber(cond.HullHealth) or 100)
	local bilge = math.floor(tonumber(cond.BilgeWater) or 0)
	local anchor = tostring(self.State.Anchor or "Raised")
	local condView = if ShipConditionRules ~= nil then ShipConditionRules.Summarize({
		HullHealth = hull,
		BilgeWater = bilge,
		Leaks = cond.Leaks,
		HatchesSecured = cond.HatchesSecured == true or self.State.HatchesSecured == true,
	}) else nil
	if condView ~= nil then
		self.ShipLabel.Text = string.format("%s · ANCHOR %s", condView.StatusText, string.upper(anchor))
	else
		self.ShipLabel.Text = string.format("HULL %d · BILGE %d · ANCHOR %s", hull, bilge, string.upper(anchor))
	end
	local weatherStage = tostring(Workspace:GetAttribute("StormWeatherStage") or "Calm")
	local seaState = tostring(Workspace:GetAttribute("StormWeatherSeaState") or "Rough")
	self.WeatherLabel.Text = string.format("WX %s · SEA %s", string.upper(weatherStage), string.upper(seaState))
	local crewCount = 0
	for _, p in ipairs(Players:GetPlayers()) do
		if p:GetAttribute("VoyageMode") == "Game" then
			crewCount += 1
		end
	end
	local seatedNames = {}
	local ship = Workspace:FindFirstChild("ExistingShip")
	local seats = ship ~= nil and ship:FindFirstChild("Seats") or nil
	if seats ~= nil then
		local labelBySeat = {
			HelmSeat = "HELM",
			PortSeat = "PORT",
			StarboardSeat = "STBD",
			LookoutSeat = "LOOK",
		}
		for _, seat in ipairs(seats:GetChildren()) do
			if seat:IsA("Seat") and seat.Occupant ~= nil then
				table.insert(seatedNames, labelBySeat[seat.Name] or string.upper(seat.Name))
			end
		end
	end
	local stationText = if #seatedNames == 0 then "NONE"
		elseif #seatedNames >= 4 then "ALL 4"
		else table.concat(seatedNames, "/")
	self.CrewLabel.Text = string.format("CREW %d/4 · STATIONS %s", crewCount, stationText)
	local unpatched = {}
	if condView ~= nil then
		for _, zone in ipairs(condView.UnpatchedZones or {}) do
			table.insert(unpatched, zone)
		end
	else
		for _, leak in ipairs(type(cond.Leaks) == "table" and cond.Leaks or {}) do
			if type(leak) == "table" and leak.IsPatched ~= true then
				table.insert(unpatched, tostring(leak.ZoneId or "Hull"))
			end
		end
		table.sort(unpatched)
	end
	local leakSignature = table.concat(unpatched, ",")
	local showedLeakToast = false
	if leakSignature ~= "" and leakSignature ~= (self.State.LastLeakSignature or "") then
		local body = if condView ~= nil and type(condView.RepairHint) == "string"
			then condView.RepairHint
			else string.format("Leak at %s — patch it at a repair point, then pump the bilge.", table.concat(unpatched, ", "))
		self:ShowToast("HULL BREACH", body, "warning")
		showedLeakToast = true
	end
	self.State.LastLeakSignature = leakSignature
	local bilgeBand = if condView ~= nil then condView.BilgeState
		elseif bilge >= 70 then "Flooding"
		elseif bilge >= 40 then "Rising"
		elseif bilge >= 10 then "Low"
		else "Dry"
	local bilgeRank = { Dry = 0, Low = 1, Rising = 2, Flooding = 3, Overflow = 4 }
	local bandRank = bilgeRank[bilgeBand] or 0
	local prevRank = bilgeRank[self.State.LastBilgeBand or "Dry"] or 0
	if bandRank > prevRank and bandRank >= 2 and not showedLeakToast then
		local body = if condView ~= nil and type(condView.RepairHint) == "string"
			then condView.RepairHint
			else "Bilge water rising — pump the bilge before it floods!"
		self:ShowToast(if bilgeBand == "Rising" then "BILGE RISING" else "BILGE FLOODING", body, "warning")
	end
	self.State.LastBilgeBand = bilgeBand
	local critical = cond.Critical == true or (condView ~= nil and condView.Critical == true) or hull <= 25 or bilge >= 70
	self.ShipLabel.TextColor3 = if critical then PAL.Red else PAL.Parchment
	local stripStroke = self.StatusStrip and self.StatusStrip:FindFirstChildOfClass("UIStroke")
	if stripStroke ~= nil then
		stripStroke.Color = if critical then PAL.Red else PAL.Brass
	end
	if critical and self.State.LastCritical ~= true then
		local body = if condView ~= nil and type(condView.RepairHint) == "string"
			then condView.RepairHint
			else "Hull or bilge critical — repair leaks and pump the bilge!"
		self:ShowToast("CRITICAL", body, "warning")
	end
	self.State.LastCritical = critical
	if self.Coordinator ~= nil then
		pcall(function()
			self.Coordinator:set("CriticalWarning", critical)
		end)
	end
	local cam = Workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local compact = vp.X < 760
	self.StatusScale.Scale = if compact then 0.82 else 1
end

-- Toast / notices --------------------------------------------------------------
function GameplayOverlay:_buildToast(gui: ScreenGui)
	local toast = makeFrame(gui, "NoticeToast", UDim2.new(0.5, 0, 0, 62), UDim2.new(0, 420, 0, 44), PAL.DarkWood, 0.06)
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.Visible = false
	addCorner(toast, 9)
	local stroke = Instance.new("UIStroke")
	stroke.Color = PAL.Brass
	stroke.Thickness = 1.5
	stroke.Parent = toast
	self.ToastStroke = stroke
	local tscale = Instance.new("UIScale")
	tscale.Name = "Scale"
	tscale.Parent = toast
	self.ToastScale = tscale
	self.ToastTitle = makeLabel(toast, "Title", "", UDim2.new(0, 12, 0, 3), UDim2.new(1, -24, 0, 18), 13, PAL.Gold)
	self.ToastBody = makeLabel(toast, "Body", "", UDim2.new(0, 12, 0, 20), UDim2.new(1, -24, 0, 20), 11, PAL.Parchment)
	self.ToastBody.TextTruncate = Enum.TextTruncate.AtEnd
	self.Toast = toast
end

function GameplayOverlay:ShowToast(title: string, body: string, kind: string?)
	if self.Toast == nil then
		return
	end
	if self.Coordinator ~= nil then
		local ok, state = pcall(function()
			return self.Coordinator:getState()
		end)
		if ok and type(state) == "table" and state.Creel == true then
			self.PendingToast = { title = title, body = body, kind = kind }
			return
		end
	end
	self.ToastTitle.Text = tostring(title or "")
	self.ToastBody.Text = tostring(body or "")
	local color = PAL.Brass
	if kind == "warning" then
		color = PAL.Amber
	elseif kind == "error" then
		color = PAL.Red
	elseif kind == "success" or kind == "action" then
		color = PAL.Gold
	end
	if self.ToastStroke ~= nil then
		self.ToastStroke.Color = color
	end
	self.ToastTitle.TextColor3 = color
	self.Toast.Visible = true
	local now = Workspace:GetServerTimeNow()
	self.State.ToastUntil = now + math.clamp(2.8 + #tostring(body or "") * 0.02, 2.8, 6.0)
end

-- Monster HUD ------------------------------------------------------------------
function GameplayOverlay:_buildMonsterHud(gui: ScreenGui)
	local frame = makeFrame(gui, "MonsterHud", UDim2.new(0.5, 0, 0, 198), UDim2.new(0, 330, 0, 42), PAL.DarkWood, 0.08)
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Visible = false
	addCorner(frame, 8)
	addStroke(frame, PAL.Amber, 1.4)
	self.MonsterFrame = frame
	self.MonsterName = makeLabel(frame, "Name", "", UDim2.new(0, 10, 0, 2), UDim2.new(1, -130, 0, 16), 12, PAL.Gold)
	self.MonsterState = makeLabel(frame, "State", "", UDim2.new(1, -120, 0, 2), UDim2.new(0, 110, 0, 16), 11, PAL.Parchment, Enum.TextXAlignment.Right)
	local _, fill = makeBar(frame, "MonsterHealthBar", UDim2.new(0, 10, 0, 22), UDim2.new(1, -20, 0, 10), PAL.Red)
	self.MonsterHealthFill = fill
end

function GameplayOverlay:_refreshMonsterHud()
	local monster = self.State.Monster
	local active = monster.Active == true
	self.MonsterFrame.Visible = active
	if not active then
		return
	end
	local name = if monster.Id == "Kraken" then "THE KRAKEN" elseif monster.Id == "AbyssalSerpent" then "THE ABYSSAL SERPENT" else tostring(monster.Id or "MONSTER")
	self.MonsterName.Text = name
	local maxH = math.max(1, tonumber(monster.MaxHealth) or 1)
	local hp = math.clamp(tonumber(monster.Health) or 0, 0, maxH)
	self.MonsterHealthFill.Size = UDim2.fromScale(math.max(0.01, hp / maxH), 1)
	local stateText
	if monster.Vulnerable then
		stateText = "WEAK POINT!"
	elseif monster.Phase == "Attacking" and type(monster.AttackSide) == "string" then
		stateText = "BRACE " .. string.upper(monster.AttackSide)
	elseif monster.Phase == "Resolved" and type(monster.Outcome) == "string" then
		stateText = string.upper(monster.Outcome)
	else
		stateText = string.upper(tostring(monster.Phase or "Active"))
	end
	self.MonsterState.Text = stateText
	self.MonsterState.TextColor3 = if monster.Vulnerable then PAL.Gold else if monster.Phase == "Attacking" then PAL.Amber else PAL.Parchment
end

-- Station / interaction prompt --------------------------------------------------
function GameplayOverlay:_buildStationPrompt(gui: ScreenGui)
	local frame = makeFrame(gui, "StationPrompt", UDim2.new(0, 12, 1, -92), UDim2.new(0, 280, 0, 62), PAL.DarkWood, 0.06)
	frame.AnchorPoint = Vector2.new(0, 1)
	frame.Visible = false
	addCorner(frame, 9)
	addStroke(frame, PAL.Brass, 1.5)
	self.PromptFrame = frame
	self.PromptTitle = makeLabel(frame, "Title", "", UDim2.new(0, 10, 0, 4), UDim2.new(1, -20, 0, 18), 13, PAL.Gold)
	local btnFrame = makeFrame(frame, "Actions", UDim2.new(0, 8, 0, 24), UDim2.new(1, -16, 0, 32), PAL.DarkWood, 1)
	btnFrame.BackgroundTransparency = 1
	for i = 1, 3 do
		local btn = makeButton(btnFrame, "Action" .. tostring(i), "", UDim2.new(0, (i - 1) * 88, 0, 0), UDim2.new(0, 84, 0, 30), 11, true)
		btn.Visible = false
		self.PromptButtons[i] = btn
	end
	self:_wirePromptButtons()
end

function GameplayOverlay:_shipRoot(): BasePart?
	local ship = Workspace:FindFirstChild("ExistingShip")
	if ship == nil then
		return nil
	end
	local root = ship:FindFirstChild("ShipRoot")
	if root ~= nil and root:IsA("BasePart") then
		return root
	end
	local primary = ship.PrimaryPart
	if primary ~= nil and primary:IsA("BasePart") then
		return primary
	end
	return nil
end

function GameplayOverlay:_characterRoot(): BasePart?
	local char = self.Player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hrp ~= nil and hrp:IsA("BasePart") then
		return hrp
	end
	return nil
end

function GameplayOverlay:_coordinatorState(): any
	if self.Coordinator == nil then
		return {}
	end
	local ok, state = pcall(function()
		return self.Coordinator:getState()
	end)
	if ok and type(state) == "table" then
		return state
	end
	return {}
end

function GameplayOverlay:_isModalOpen(): boolean
	if self.CookingFrame.Visible or self.RefitFrame.Visible or self.DebriefFrame.Visible or (self.AtlasFrame ~= nil and self.AtlasFrame.Visible) or (self.ShipSystemsFrame ~= nil and self.ShipSystemsFrame.Visible) then
		return true
	end
	if self.Coordinator ~= nil then
		local state = self:_coordinatorState()
		if state.ModalOpen == true or state.FishingMinigame == true or state.Creel == true then
			return true
		end
	end
	return false
end

function GameplayOverlay:_isHelmActive(): boolean
	if self.PlayerGui ~= nil and self.PlayerGui:GetAttribute("ShipHelmActive") == true then
		return true
	end
	local pg = self.PlayerGui or self.Player:FindFirstChildOfClass("PlayerGui")
	local shipHud = pg ~= nil and pg:FindFirstChild("ShipHudGui") or nil
	if shipHud ~= nil then
		if shipHud:GetAttribute("ShipHudHelmActive") == true or shipHud:GetAttribute("ShipHelmActive") == true then
			return true
		end
	end
	return false
end

function GameplayOverlay:_isCharacterAlive(): boolean
	local char = self.Player.Character
	if char == nil then
		return false
	end
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return false
	end
	local root = char:FindFirstChild("HumanoidRootPart")
	return root ~= nil and root:IsA("BasePart")
end

-- Blocks the cooker prompt/held fish/ E action while another UI owns input:
-- food/refit/debrief modals, chart, crew ping wheel, fishing minigame, creel,
-- helm control, salvage search or a dead/removed character. Typing is handled
-- separately for key input so the prompt can stay visible.
function GameplayOverlay:_isCookerBlocked(): boolean
	if self:_isModalOpen() then
		return true
	end
	if self.State.Search ~= nil then
		return true
	end
	if self:_isHelmActive() then
		return true
	end
	if not self:_isCharacterAlive() then
		return true
	end
	local state = self:_coordinatorState()
	if state.Fishing == true
		or state.FishingMinigame == true
		or state.Creel == true
		or state.Chart == true
		or state.PingWheel == true
		or state.RefitPanel == true
		or state.Debrief == true
		or state.CookingPanel == true
		or state.ShipSystemsPanel == true
	then
		return true
	end
	if self.PlayerGui ~= nil then
		if self.PlayerGui:GetAttribute("HudCreelOpen") == true or self.PlayerGui:GetAttribute("HudFishingMinigame") == true then
			return true
		end
	end
	return false
end

function GameplayOverlay:_setPromptActions(actions: { { Text: string, Callback: () -> () } })
	for i, btn in ipairs(self.PromptButtons) do
		local spec = actions[i]
		if spec ~= nil then
			btn.Visible = true
			btn.Text = spec.Text
			btn:SetAttribute("ActionIndex", i)
			self.PromptActions = self.PromptActions or {}
			self.PromptActions[i] = spec.Callback
		else
			btn.Visible = false
			if self.PromptActions ~= nil then
				self.PromptActions[i] = nil
			end
		end
	end
end

function GameplayOverlay:_wirePromptButtons()
	for i, btn in ipairs(self.PromptButtons) do
		btn.Activated:Connect(function()
			local actions = self.PromptActions
			local cb = actions and actions[i]
			if type(cb) == "function" then
				pcall(cb)
			end
		end)
	end
end

function GameplayOverlay:_sendStation(stationId: string, action: string)
	if self.Remotes.RequestStationAction ~= nil then
		pcall(function()
			self.Remotes.RequestStationAction:FireServer(stationId, action)
		end)
	end
end

function GameplayOverlay:_requestFishingCast()
	local tide = ReplicatedStorage:FindFirstChild("TempestTide")
	local remotesFolder = tide ~= nil and tide:FindFirstChild("Remotes") or nil
	local intent = remotesFolder ~= nil and remotesFolder:FindFirstChild("FishingIntent") or nil
	if intent ~= nil and intent:IsA("BindableEvent") then
		pcall(function()
			intent:Fire("Cast")
		end)
		return
	end
	-- Fallback if FishingClient has not created the local intent signal yet.
	self:_sendStation("FishingRail", "Use")
end

function GameplayOverlay:_updateStationPrompt()
	self.State.CookerNearest = false
	if self.PromptFrame == nil then
		return
	end
	if self:_isModalOpen() or self.State.Search ~= nil then
		self.PromptFrame.Visible = false
		self.State.LastStationId = nil
		return
	end
	local cam = Workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local compactViewport = vp.X < 900
	self.PromptFrame.Position = if compactViewport then UDim2.new(0, 12, 1, -190) else UDim2.new(0, 12, 1, -96)
	local root = self:_characterRoot()
	if root == nil then
		self.PromptFrame.Visible = false
		return
	end
	local phase = tostring(Workspace:GetAttribute("TT_VoyagePhase") or self.State.Phase or "")
	if phase == "AwaitingValidatedPlayers" or phase == "Debrief" or phase == "Aborted" then
		self.PromptFrame.Visible = false
		return
	end
	local pos = root.Position
	local bestKind, bestId, bestDist, bestTitle, bestPart = nil, nil, math.huge, nil, nil
	-- Salvage nodes first (wreck field).
	for _, inst in ipairs(CollectionService:GetTagged("TT_SalvageNode")) do
		if inst:IsA("BasePart") and inst:IsDescendantOf(Workspace) then
			local d = (pos - inst.Position).Magnitude
			if d <= 14 and d < bestDist then
				local nodeId = inst:GetAttribute("NodeId")
				if type(nodeId) == "string" and inst:GetAttribute("OpenedBySession") == nil then
					bestKind, bestId, bestDist, bestTitle, bestPart = "salvage", nodeId, d, "Salvage Cache", inst
				end
			end
		end
	end
	-- Refit counter.
	for _, inst in ipairs(CollectionService:GetTagged("TT_TunnelRefitPoint")) do
		if inst:IsA("BasePart") and inst:IsDescendantOf(Workspace) then
			local d = (pos - inst.Position).Magnitude
			if d <= 18 and d < bestDist then
				bestKind, bestId, bestDist, bestTitle, bestPart = "refit", "TunnelRefitPoint", d, "Ship Refit Counter", inst
			end
		end
	end
	-- Ship stations.
	for _, inst in ipairs(CollectionService:GetTagged("TT_Station")) do
		if inst:IsA("BasePart") and inst:IsDescendantOf(Workspace) then
			local maxDist = (tonumber(inst:GetAttribute("MaxUseDistance")) or 12) + 3
			local d = (pos - inst.Position).Magnitude
			if d <= maxDist and d < bestDist then
				local stationId = inst:GetAttribute("StationId")
				if type(stationId) == "string" then
					bestKind, bestId, bestDist, bestTitle, bestPart = "station", stationId, d, tostring(inst:GetAttribute("DisplayName") or stationId), inst
				end
			end
		end
	end
	if bestId == nil then
		self.PromptFrame.Visible = false
		self.State.LastStationId = nil
		return
	end
	if bestKind == "station" and bestPart ~= nil then
		local st = tostring(bestPart:GetAttribute("StationType") or "")
		if st == "Helm" or st == "Fishing" then
			self.PromptFrame.Visible = false
			self.State.LastStationId = nil
			return
		end
		if st == "Cooker" or tostring(bestId) == "GalleyCooker" then
			-- Owned by the compact non-modal cooker prompt below.
			self.PromptFrame.Visible = false
			self.State.LastStationId = nil
			self.State.CookerNearest = true
			return
		end
		if st == "Harpoon" then
			-- Rev3 39.4: launcher prompts stay hidden until a verified real
			-- weapon model is registered. No fake cannon/harpoon placeholders.
			local assets = ReplicatedStorage:FindFirstChild("TempestTideAssets")
			local props = assets ~= nil and assets:FindFirstChild("ShipProps") or nil
			local hasHarpoon = props ~= nil and props:FindFirstChild("Ship_Harpoon_A") ~= nil
			if not hasHarpoon then
				self.PromptFrame.Visible = false
				self.State.LastStationId = nil
				return
			end
		end
	end
	self.PromptFrame.Visible = true
	if self.State.LastStationId == bestKind .. ":" .. tostring(bestId) then
		return
	end
	self.State.LastStationId = bestKind .. ":" .. tostring(bestId)
	self.PromptTitle.Text = tostring(bestTitle or "Interact")
	if bestKind == "salvage" then
		local nodeId = tostring(bestId)
		self:_setPromptActions({
			{ Text = "SEARCH", Callback = function()
				if self.Remotes.RequestSalvageSearch ~= nil then
					pcall(function()
						self.Remotes.RequestSalvageSearch:FireServer(nodeId)
					end)
				end
			end },
		})
	elseif bestKind == "refit" then
		local refitActions = {
			{ Text = "OPEN REFITS", Callback = function()
				self:OpenRefitPanel()
			end },
		}
		if phase == "Closed" then
			table.insert(refitActions, { Text = "NEXT VOYAGE", Callback = function()
				if self.Remotes.RequestContinueVoyage ~= nil then
					pcall(function()
						self.Remotes.RequestContinueVoyage:FireServer()
					end)
				end
			end })
		end
		self:_setPromptActions(refitActions)
	else
		local stationId = tostring(bestId)
		local stationType = bestPart and tostring(bestPart:GetAttribute("StationType") or "") or ""
		if stationType == "SailTrim" then
			self:_setPromptActions({
				{ Text = "TRIM +", Callback = function() self:_sendStation(stationId, "Increase") end },
				{ Text = "TRIM −", Callback = function() self:_sendStation(stationId, "Decrease") end },
			})
		elseif stationType == "Anchor" then
			self:_setPromptActions({
				{ Text = if self.State.Anchor == "Raised" then "LOWER ANCHOR" else "RAISE ANCHOR", Callback = function() self:_sendStation(stationId, "Toggle") end },
			})
		elseif stationType == "BilgePump" then
			self:_setPromptActions({ { Text = "PUMP BILGE", Callback = function() self:_sendStation(stationId, "Pump") end } })
		elseif stationType == "Repair" then
			self:_setPromptActions({ { Text = "REPAIR LEAK", Callback = function() self:_sendStation(stationId, "Repair") end } })
		elseif stationType == "Harpoon" then
			self:_setPromptActions({ { Text = "FIRE HARPOON", Callback = function()
				if self.Remotes.HarpoonRequest ~= nil then
					local cam = Workspace.CurrentCamera
					local aim = if cam ~= nil then cam.CFrame.LookVector else Vector3.new(0, 0, -1)
					pcall(function()
						self.Remotes.HarpoonRequest:FireServer(stationId, aim)
					end)
				end
			end } })
		elseif stationType == "Cargo" then
			self:_setPromptActions({ { Text = "CHECK HOLD", Callback = function() self:_sendStation(stationId, "Check") end } })
		elseif stationType == "Navigation" then
			self:_setPromptActions({ { Text = "OPEN CHART", Callback = function()
				if type(self.Hooks.OpenChart) == "function" then
					self.Hooks.OpenChart()
				end
			end } })
		elseif stationType == "Helm" then
			self:_setPromptActions({})
		elseif stationType == "Fishing" then
			self:_setPromptActions({})
		else
			self:_setPromptActions({ { Text = "USE", Callback = function() self:_sendStation(stationId, "Use") end } })
		end
	end
end

-- Salvage search progress -------------------------------------------------------
function GameplayOverlay:_buildSalvageProgress(gui: ScreenGui)
	local frame = makeFrame(gui, "SalvageProgress", UDim2.new(0.5, 0, 0, 216), UDim2.new(0, 300, 0, 42), PAL.DarkWood, 0.08)
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Visible = false
	addCorner(frame, 8)
	addStroke(frame, PAL.Brass, 1.4)
	self.SalvageFrame = frame
	self.SalvageLabel = makeLabel(frame, "Label", "SEARCHING…", UDim2.new(0, 10, 0, 3), UDim2.new(1, -20, 0, 17), 12, PAL.Gold)
	local _, fill = makeBar(frame, "SalvageBar", UDim2.new(0, 10, 0, 25), UDim2.new(1, -20, 0, 9), PAL.Brass)
	self.SalvageFill = fill
end

-- Galley food panel: cooked fish/eating plus helm-panel raw cook + claim -------
function GameplayOverlay:_buildCookingPanel(gui: ScreenGui)
	local frame, scale = makeModal(gui, "CookingPanel", Vector2.new(390, 336))
	self.CookingFrame = frame
	self.CookingScale = scale
	local body = makeParchmentBody(frame)
	self.CookingBody = body
	makeLabel(body, "Title", "GALLEY FOOD", UDim2.new(0, 12, 0, 6), UDim2.new(1, -60, 0, 22), 18, PAL.Ink)
	local close = makeButton(body, "Close", "X", UDim2.new(1, -36, 0, 8), UDim2.new(0, 26, 0, 24), 13, true)
	self.CookingClose = close
	close.Activated:Connect(function()
		self:CloseCookingPanel()
	end)
	self.CookingStatus = makeLabel(body, "CookingStatus", "Cooker idle · 30s per fish", UDim2.new(0, 12, 0, 28), UDim2.new(1, -24, 0, 16), 11, PAL.Muted)
	self.CookClaimButton = makeButton(body, "CookClaim", "CLAIM", UDim2.new(1, -102, 0, 48), UDim2.new(0, 90, 0, 20), 11, true)
	self.CookClaimButton.Visible = false
	self.CookClaimButton.Activated:Connect(function()
		self:_claimCookedFromPanel()
	end)
	makeLabel(body, "RawTitle", "RAW CATCH — COOK (30s)", UDim2.new(0, 12, 0, 50), UDim2.new(1, -114, 0, 16), 12, PAL.Muted)
	self.RawList = Instance.new("ScrollingFrame")
	self.RawList.Name = "RawList"
	self.RawList.Position = UDim2.new(0, 12, 0, 70)
	self.RawList.Size = UDim2.new(1, -24, 0, 84)
	self.RawList.BackgroundTransparency = 1
	self.RawList.BorderSizePixel = 0
	self.RawList.ScrollBarThickness = 4
	self.RawList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	self.RawList.CanvasSize = UDim2.new(0, 0, 0, 0)
	self.RawList.Parent = body
	makeLabel(body, "CookedTitle", "COOKED FISH — EAT", UDim2.new(0, 12, 0, 160), UDim2.new(1, -24, 0, 16), 12, PAL.Muted)
	self.CookedList = Instance.new("ScrollingFrame")
	self.CookedList.Name = "CookedList"
	self.CookedList.Position = UDim2.new(0, 12, 0, 178)
	self.CookedList.Size = UDim2.new(1, -24, 1, -190)
	self.CookedList.BackgroundTransparency = 1
	self.CookedList.BorderSizePixel = 0
	self.CookedList.ScrollBarThickness = 4
	self.CookedList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	self.CookedList.CanvasSize = UDim2.new(0, 0, 0, 0)
	self.CookedList.Parent = body
end

function GameplayOverlay:_claimCookedFromPanel()
	local cooking = self.State.Cooking
	if type(cooking) ~= "table" or tostring(cooking.State or "") ~= "Ready" then
		return
	end
	if tonumber(cooking.CookOwner) ~= self.Player.UserId then
		return
	end
	local cookId = tostring(cooking.CookId or "")
	if cookId == "" or self.Remotes == nil or self.Remotes.RequestClaimCookedFish == nil then
		return
	end
	local now = Workspace:GetServerTimeNow()
	if now < (self.CookerActionPendingUntil or 0) then
		return
	end
	self.CookerActionPendingUntil = now + 0.6
	pcall(function()
		self.Remotes.RequestClaimCookedFish:FireServer(cookId)
	end)
end

function GameplayOverlay:_refreshGalleyStatus()
	if self.CookingStatus == nil then
		return
	end
	local cooking = self.State.Cooking
	local state = if type(cooking) == "table" then tostring(cooking.State or "Idle") else "Idle"
	local ownerId = if type(cooking) == "table" then tonumber(cooking.CookOwner) else nil
	local isOwner = ownerId ~= nil and ownerId == self.Player.UserId
	if state == "Cooking" then
		local remaining = math.max(0, (tonumber(cooking.FinishAt) or Workspace:GetServerTimeNow()) - Workspace:GetServerTimeNow())
		if isOwner then
			self.CookingStatus.Text = string.format("Cooker: COOKING · %ds remaining", math.ceil(remaining))
		else
			self.CookingStatus.Text = string.format("Cooker: cooking for %s · %ds", tostring(cooking.CookOwnerName or "crew"), math.ceil(remaining))
		end
	elseif state == "Ready" then
		self.CookingStatus.Text = if isOwner then "Cooker: ✓ COOKED — claim below" else "Cooker: ready for " .. tostring(cooking and cooking.CookOwnerName or "crew")
	else
		self.CookingStatus.Text = "Cooker idle · 30s per fish"
	end
	if self.CookClaimButton ~= nil then
		self.CookClaimButton.Visible = state == "Ready" and isOwner
	end
end

function GameplayOverlay:OpenCookingPanel()
	if self.CookingFrame.Visible then
		return
	end
	self.CookingFrame.Visible = true
	if self.Coordinator ~= nil then
		pcall(function()
			self.Coordinator:set("CookingPanel", true)
		end)
	end
	self:_renderFoodPanel()
end

function GameplayOverlay:CloseCookingPanel()
	self.CookingFrame.Visible = false
	if self.Coordinator ~= nil then
		pcall(function()
			self.Coordinator:set("CookingPanel", false)
		end)
	end
end

function GameplayOverlay:_renderFoodPanel()
	local list = self.CookedList
	local rawList = self.RawList
	if list == nil then
		return
	end
	for _, child in ipairs(list:GetChildren()) do
		child:Destroy()
	end
	if rawList ~= nil then
		for _, child in ipairs(rawList:GetChildren()) do
			child:Destroy()
		end
	end
	local cooking = self.State.Cooking
	local cookState = if type(cooking) == "table" then tostring(cooking.State or "Idle") else "Idle"
	local cookerBusy = cookState == "Cooking" or cookState == "Ready"

	-- Raw catch list: solo helm cooking runs through the same server-validated
	-- RequestCookFish remote as the physical galley station.
	local raw = if self.State.Inventory ~= nil and type(self.State.Inventory.Raw) == "table" then self.State.Inventory.Raw else {}
	local rawCount = 0
	if rawList ~= nil then
		for _, entry in ipairs(raw) do
			if type(entry) == "table" then
				local itemId = tostring(entry.ItemId or "")
				if itemId ~= "" then
					local row = makeFrame(rawList, "RawRow", UDim2.new(0, 0, 0, rawCount * 36), UDim2.new(1, -6, 0, 32), PAL.ParchmentDark, 0.35)
					row.BorderSizePixel = 0
					addCorner(row, 5)
					local displayName = tostring(entry.DisplayName or entry.SpeciesId or "Fish")
					local rarity = tostring(entry.Rarity or "Common")
					local weight = tonumber(entry.WeightKg)
					local detail = if weight ~= nil
						then string.format("%s · %s · %.1f kg", displayName, rarity, weight)
						else string.format("%s · %s", displayName, rarity)
					makeLabel(row, "Name", detail, UDim2.new(0, 8, 0, 0), UDim2.new(1, -66, 1, 0), 11, PAL.Ink)
					local cook = makeButton(row, "Action", if cookerBusy then "BUSY" else "COOK", UDim2.new(1, -56, 0, 3), UDim2.new(0, 50, 0, 26), 10, not cookerBusy)
					cook.Active = not cookerBusy
					cook.AutoButtonColor = not cookerBusy
					cook.Activated:Connect(function()
						if cookerBusy then
							return
						end
						local now = Workspace:GetServerTimeNow()
						if now < (self.CookerActionPendingUntil or 0) then
							return
						end
						if self.Remotes == nil or self.Remotes.RequestCookFish == nil then
							return
						end
						self.CookerActionPendingUntil = now + 0.5
						pcall(function()
							self.Remotes.RequestCookFish:FireServer(itemId)
						end)
					end)
					rawCount += 1
				end
			end
		end
		if rawCount == 0 then
			local empty = makeLabel(rawList, "Empty", "No raw fish yet. Catch one at the fishing rail, then cook it here or at the galley.", UDim2.new(0, 4, 0, 4), UDim2.new(0.96, 0, 0, 44), 11, PAL.Muted)
			empty.TextWrapped = true
			empty.TextYAlignment = Enum.TextYAlignment.Top
		end
	end

	local cooked = if self.State.Inventory ~= nil and type(self.State.Inventory.Cooked) == "table" then self.State.Inventory.Cooked else {}
	local count = 0
	for _, entry in ipairs(cooked) do
		if type(entry) == "table" then
			local itemId = tostring(entry.ItemId or "")
			if itemId ~= "" then
				local row = makeFrame(list, "Row", UDim2.new(0, 0, 0, count * 36), UDim2.new(1, -6, 0, 32), PAL.ParchmentDark, 0.35)
				row.BorderSizePixel = 0
				addCorner(row, 5)
				local displayName = tostring(entry.DisplayName or entry.SpeciesId or "Fish")
				local rarity = tostring(entry.Rarity or "Common")
				local weight = tonumber(entry.WeightKg)
				local detail = if weight ~= nil
					then string.format("%s · %s · %.1f kg", displayName, rarity, weight)
					else string.format("%s · %s", displayName, rarity)
				makeLabel(row, "Name", detail, UDim2.new(0, 8, 0, 0), UDim2.new(1, -66, 1, 0), 11, PAL.Ink)
				local eat = makeButton(row, "Action", "EAT", UDim2.new(1, -56, 0, 3), UDim2.new(0, 50, 0, 26), 10, true)
				eat.Activated:Connect(function()
					if self.Remotes.RequestEatFish ~= nil then
						pcall(function()
							self.Remotes.RequestEatFish:FireServer(itemId)
						end)
					end
				end)
				count += 1
			end
		end
	end
	if count == 0 then
		local empty = makeLabel(list, "Empty", "No cooked fish yet. Cook a raw catch — ready in 30s.", UDim2.new(0, 4, 0, 4), UDim2.new(0.96, 0, 0, 44), 11, PAL.Muted)
		empty.TextWrapped = true
		empty.TextYAlignment = Enum.TextYAlignment.Top
	end
	self:_refreshGalleyStatus()
end

-- Compact non-modal galley cooker prompt ----------------------------------------
function GameplayOverlay:_buildCookerPrompt(gui: ScreenGui)
	local frame = makeFrame(gui, "CookerPrompt", UDim2.new(0, 12, 1, -96), UDim2.new(0, 300, 0, 116), PAL.DarkWood, 0.04)
	frame.AnchorPoint = Vector2.new(0, 1)
	frame.Visible = false
	addCorner(frame, 9)
	addStroke(frame, PAL.Brass, 1.5)
	self.CookerPrompt = frame
	local scale = Instance.new("UIScale")
	scale.Name = "Scale"
	scale.Parent = frame
	self.CookerScale = scale

	self.CookerTitle = makeLabel(frame, "Title", "GALLEY COOKER", UDim2.new(0, 10, 0, 7), UDim2.new(1, -84, 0, 16), 12, PAL.Gold)
	local food = makeButton(frame, "FoodButton", "FOOD", UDim2.new(1, -66, 0, 6), UDim2.new(0, 56, 0, 24), 10, true)
	food.Visible = false
	self.CookerFoodButton = food
	food.Activated:Connect(function()
		if self.CookingFrame ~= nil and self.CookingFrame.Visible then
			return
		end
		self:OpenCookingPanel()
	end)

	local selector = makeFrame(frame, "Selector", UDim2.new(0, 10, 0, 32), UDim2.new(1, -20, 0, 34), PAL.WoodLight, 0.12)
	selector.BorderSizePixel = 0
	addCorner(selector, 6)
	addStroke(selector, PAL.AgedGold, 1)
	selector.Visible = false
	self.CookerSelector = selector
	local prev = makeButton(selector, "Prev", "‹", UDim2.new(0, 4, 0, 4), UDim2.new(0, 28, 0, 28), 16, false)
	self.CookerPrev = prev
	prev.Activated:Connect(function()
		if self.HeldFish ~= nil then
			self.HeldFish:Cycle(-1)
		end
	end)
	local nextButton = makeButton(selector, "Next", "›", UDim2.new(1, -32, 0, 4), UDim2.new(0, 28, 0, 28), 16, false)
	self.CookerNext = nextButton
	nextButton.Activated:Connect(function()
		if self.HeldFish ~= nil then
			self.HeldFish:Cycle(1)
		end
	end)
	self.CookerFishLabel = makeLabel(selector, "FishLabel", "", UDim2.new(0, 34, 0, 0), UDim2.new(1, -68, 1, 0), 12, PAL.Parchment, Enum.TextXAlignment.Center)

	self.CookerStatus = makeLabel(frame, "Status", "", UDim2.new(0, 12, 0, 32), UDim2.new(1, -24, 0, 22), 14, PAL.Parchment)
	self.CookerStatus.Visible = false
	self.CookerSub = makeLabel(frame, "Sub", "", UDim2.new(0, 12, 0, 54), UDim2.new(1, -24, 0, 16), 10, PAL.ParchmentDark)
	self.CookerSub.Visible = false
	self.CookerProgressTrack, self.CookerProgressFill = makeBar(frame, "CookerProgress", UDim2.new(0, 10, 0, 58), UDim2.new(1, -20, 0, 8), PAL.Amber)
	self.CookerProgressTrack.Visible = false
	local action = makeButton(frame, "Action", "[E] PLACE FISH", UDim2.new(0, 10, 1, -8), UDim2.new(1, -20, 0, 36), 12, true)
	action.AnchorPoint = Vector2.new(0, 1)
	action.Visible = false
	self.CookerAction = action
	action.Activated:Connect(function()
		self:_cookerPrimaryAction()
	end)
end

function GameplayOverlay:_getSelectedRawFish(): any?
	if self.HeldFish ~= nil then
		return self.HeldFish:GetSelected()
	end
	local raw = if self.State.Inventory ~= nil and type(self.State.Inventory.Raw) == "table" then self.State.Inventory.Raw else {}
	for _, entry in ipairs(raw) do
		if type(entry) == "table" and type(entry.ItemId) == "string" and entry.ItemId ~= "" then
			return entry
		end
	end
	return nil
end

function GameplayOverlay:_publishCookerPromptAttributes(visible: boolean, mode: string, state: string, actionKind: string, selectedItemId: string)
	if self.PlayerGui == nil then
		return
	end
	local signature = string.format("%s|%s|%s|%s|%s", tostring(visible), mode, state, actionKind, selectedItemId)
	if signature == (self.LastCookerPromptPublish or "") then
		return
	end
	self.LastCookerPromptPublish = signature
	self.PlayerGui:SetAttribute("CookerPromptVisible", visible)
	self.PlayerGui:SetAttribute("CookerPromptMode", mode)
	self.PlayerGui:SetAttribute("CookerPromptState", state)
	self.PlayerGui:SetAttribute("CookerPromptAction", actionKind)
	self.PlayerGui:SetAttribute("CookerSelectedItemId", selectedItemId)
end

function GameplayOverlay:_updateCookerPrompt()
	if self.CookingFrame ~= nil and self.CookingFrame.Visible then
		self:_refreshGalleyStatus()
	end
	if self.CookerPrompt == nil then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local visible = self.State.CookerNearest == true and not self:_isCookerBlocked()
	if visible and not self:_isCharacterAlive() then
		visible = false
	end
	local cam = Workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local compactViewport = vp.X < 900
	self.CookerPrompt.Position = if compactViewport then UDim2.new(0, 12, 1, -190) else UDim2.new(0, 12, 1, -96)
	self.CookerScale.Scale = math.clamp((vp.X - 40) / 300, 0.72, 1)
	if not visible then
		if self.CookerPrompt.Visible then
			self.CookerPrompt.Visible = false
		end
		self.CookerFoodButton.Visible = false
		self:_publishCookerPromptAttributes(false, "Hidden", "Idle", "None", "")
		return
	end

	local cooking = self.State.Cooking
	local state = if type(cooking) == "table" then tostring(cooking.State or "Idle") else "Idle"
	if state ~= "Cooking" and state ~= "Ready" then
		state = "Idle"
	end
	local ownerId = if type(cooking) == "table" then tonumber(cooking.CookOwner) else nil
	local isOwner = ownerId ~= nil and ownerId == self.Player.UserId
	local selected = self:_getSelectedRawFish()
	local selectedItemId = if selected ~= nil then tostring(selected.ItemId or "") else ""
	local cooked = if self.State.Inventory ~= nil and type(self.State.Inventory.Cooked) == "table" then self.State.Inventory.Cooked else {}
	self.CookerFoodButton.Visible = #cooked > 0

	self.CookerSelector.Visible = false
	self.CookerStatus.Visible = false
	self.CookerSub.Visible = false
	self.CookerProgressTrack.Visible = false
	self.CookerAction.Visible = false

	local mode = "IdleEmpty"
	local actionKind = "None"
	local height = 84
	if state == "Idle" then
		if selected ~= nil then
			mode = "IdleRaw"
			actionKind = "PlaceFish"
			height = 116
			local displayName = tostring(selected.DisplayName or selected.SpeciesId or "Fish")
			local weight = tonumber(selected.WeightKg) or 0
			self.CookerFishLabel.Text = string.format("%s  %.1f kg", displayName, weight)
			self.CookerSelector.Visible = true
			self.CookerAction.Text = "[E] PLACE FISH"
			self.CookerAction.Visible = true
		else
			mode = "IdleEmpty"
			height = 84
			self.CookerStatus.Position = UDim2.new(0, 12, 0, 32)
			self.CookerStatus.Size = UDim2.new(1, -24, 0, 22)
			self.CookerStatus.TextSize = 14
			self.CookerStatus.TextColor3 = PAL.Amber
			self.CookerStatus.Text = "RAW FISH REQUIRED"
			self.CookerStatus.Visible = true
			self.CookerSub.Position = UDim2.new(0, 12, 0, 54)
			self.CookerSub.Size = UDim2.new(1, -24, 0, 16)
			self.CookerSub.Text = "Catch a fish at the fishing rail."
			self.CookerSub.Visible = true
		end
	elseif state == "Cooking" then
		height = 88
		local total = math.max(1, tonumber(cooking.CookSeconds) or 30)
		local finishAt = tonumber(cooking.FinishAt) or now
		local remaining = math.max(0, finishAt - now)
		local seconds = math.max(0, math.ceil(remaining))
		self.CookerStatus.Position = UDim2.new(0, 12, 0, 32)
		self.CookerStatus.Size = UDim2.new(1, -24, 0, 22)
		self.CookerStatus.TextSize = 14
		if isOwner then
			mode = "CookingOwn"
			self.CookerStatus.TextColor3 = PAL.Gold
			self.CookerStatus.Text = string.format("COOKING · %ds", seconds)
		else
			mode = "CookingOther"
			self.CookerStatus.TextColor3 = PAL.Parchment
			self.CookerStatus.Text = string.format("Cooking · %s · %ds", tostring(cooking.CookOwnerName or "Crew"), seconds)
		end
		self.CookerStatus.Visible = true
		local progress = math.clamp(1 - remaining / total, 0, 1)
		self.CookerProgressFill.Size = UDim2.fromScale(math.max(0.02, progress), 1)
		self.CookerProgressTrack.Visible = true
	else
		if isOwner then
			mode = "ReadyOwn"
			actionKind = "ClaimFish"
			height = 116
			self.CookerStatus.Position = UDim2.new(0, 12, 0, 32)
			self.CookerStatus.Size = UDim2.new(1, -24, 0, 22)
			self.CookerStatus.TextSize = 14
			self.CookerStatus.TextColor3 = PAL.Gold
			self.CookerStatus.Text = "✓ COOKED"
			self.CookerStatus.Visible = true
			self.CookerSub.Position = UDim2.new(0, 12, 0, 54)
			self.CookerSub.Size = UDim2.new(1, -24, 0, 16)
			self.CookerSub.Text = string.format("%s · %s", tostring(cooking.DisplayName or "Fish"), tostring(cooking.FishRarity or "Common"))
			self.CookerSub.Visible = true
			self.CookerAction.Text = "[E] CLAIM FISH"
			self.CookerAction.Visible = true
		else
			mode = "ReadyOther"
			height = 84
			self.CookerStatus.Position = UDim2.new(0, 12, 0, 32)
			self.CookerStatus.Size = UDim2.new(1, -24, 0, 22)
			self.CookerStatus.TextSize = 14
			self.CookerStatus.TextColor3 = PAL.Parchment
			self.CookerStatus.Text = string.format("Ready for %s", tostring(cooking.CookOwnerName or "Crew"))
			self.CookerStatus.Visible = true
		end
	end

	self.CookerPrompt.Size = UDim2.new(0, 300, 0, height)
	if not self.CookerPrompt.Visible then
		self.CookerPrompt.Visible = true
	end
	self:_publishCookerPromptAttributes(true, mode, state, actionKind, selectedItemId)
end

function GameplayOverlay:_cookingRejectText(reason: string): string
	local text = COOKER_REJECT_TEXT[reason]
	if text ~= nil then
		return text
	end
	if reason ~= "" then
		return string.format("Cooking unavailable (%s).", reason)
	end
	return "Cooking is unavailable right now."
end

function GameplayOverlay:_sendCookingStateRequest()
	local remote = self.Remotes ~= nil and self.Remotes.RequestCookingState or nil
	if remote == nil then
		return
	end
	local now = Workspace:GetServerTimeNow()
	self.CookingStateRetries += 1
	self.CookingStateNextRequestAt = now + self.CookingStateRetryDelay
	self.CookingStateRetryDelay = 8
	pcall(function()
		remote:FireServer()
	end)
end

function GameplayOverlay:_refreshCookingPresentation()
	if self.HeldFish ~= nil then
		self.HeldFish:Refresh()
	end
	if self.CookingFrame ~= nil and self.CookingFrame.Visible then
		self:_renderFoodPanel()
	end
	self:_updateCookerPrompt()
end

function GameplayOverlay:_cookerPrimaryAction()
	if self:_isCookerBlocked() or self.State.CookerNearest ~= true then
		return
	end
	local now = Workspace:GetServerTimeNow()
	if now < (self.CookerActionPendingUntil or 0) then
		return
	end
	local cooking = self.State.Cooking
	local state = if type(cooking) == "table" then tostring(cooking.State or "Idle") else "Idle"
	if state == "Idle" then
		local selected = self:_getSelectedRawFish()
		if selected == nil then
			return
		end
		local itemId = tostring(selected.ItemId or "")
		if itemId == "" or self.Remotes == nil or self.Remotes.RequestCookFish == nil then
			return
		end
		self.CookerActionPendingUntil = now + 0.5
		local ok = pcall(function()
			self.Remotes.RequestCookFish:FireServer(itemId)
		end)
		if not ok then
			self.CookerActionPendingUntil = 0
		end
	elseif state == "Ready" then
		if tonumber(cooking.CookOwner) ~= self.Player.UserId then
			return
		end
		local cookId = tostring(cooking.CookId or "")
		if cookId == "" or self.Remotes == nil or self.Remotes.RequestClaimCookedFish == nil then
			return
		end
		self.CookerActionPendingUntil = now + 0.6
		local ok = pcall(function()
			self.Remotes.RequestClaimCookedFish:FireServer(cookId)
		end)
		if not ok then
			self.CookerActionPendingUntil = 0
		end
	end
end

function GameplayOverlay:_onCookerKey()
	if self.CookerPrompt == nil or not self.CookerPrompt.Visible then
		return
	end
	if self.State.CookerNearest ~= true then
		return
	end
	if self:_isCookerBlocked() then
		return
	end
	if UserInputService:GetFocusedTextBox() ~= nil then
		return
	end
	self:_cookerPrimaryAction()
end

function GameplayOverlay:_connectInput()
	self.InputConnections = {}
	local began = UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.E then
			if gameProcessed then
				return
			end
			if self.EKeyDown then
				return
			end
			self.EKeyDown = true
			self:_onCookerKey()
		elseif key == Enum.KeyCode.Escape then
			if self.CookingFrame ~= nil and self.CookingFrame.Visible then
				self:CloseCookingPanel()
			end
		end
	end)
	table.insert(self.InputConnections, began)
	local ended = UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.E then
			self.EKeyDown = false
		end
	end)
	table.insert(self.InputConnections, ended)
	local focusLost = UserInputService.WindowFocusReleased:Connect(function()
		self.EKeyDown = false
	end)
	table.insert(self.InputConnections, focusLost)
end

-- Refit panel -------------------------------------------------------------------
function GameplayOverlay:_buildRefitPanel(gui: ScreenGui)
	local frame, scale = makeModal(gui, "RefitPanel", Vector2.new(430, 330))
	self.RefitFrame = frame
	self.RefitScale = scale
	local body = makeParchmentBody(frame)
	self.RefitBody = body
	makeLabel(body, "Title", "SHIP REFITS", UDim2.new(0, 12, 0, 6), UDim2.new(1, -60, 0, 22), 18, PAL.Ink)
	local close = makeButton(body, "Close", "X", UDim2.new(1, -36, 0, 8), UDim2.new(0, 26, 0, 24), 13, true)
	close.Activated:Connect(function()
		self:CloseRefitPanel()
	end)
	self.RefitSummary = makeLabel(body, "Summary", "Marks 0 · Rank 1", UDim2.new(0, 12, 0, 31), UDim2.new(1, -24, 0, 18), 12, PAL.Muted)
	self.RefitNote = makeLabel(body, "Note", "Refits are installed at the tunnel counter and apply to the next voyage.", UDim2.new(0, 12, 1, -44), UDim2.new(1, -148, 0, 32), 11, PAL.Muted)
	self.RefitNote.TextWrapped = true
	self.RefitSail = makeButton(body, "NextVoyage", "NEXT VOYAGE", UDim2.new(1, -128, 1, -38), UDim2.new(0, 112, 0, 30), 12, true)
	self.RefitSail.Visible = false
	self.RefitSail.Activated:Connect(function()
		if self.Remotes.RequestContinueVoyage ~= nil then
			pcall(function()
				self.Remotes.RequestContinueVoyage:FireServer()
			end)
		end
		self:CloseRefitPanel()
	end)
end

function GameplayOverlay:OpenRefitPanel()
	self.RefitFrame.Visible = true
	if self.Coordinator ~= nil then
		pcall(function()
			self.Coordinator:set("RefitPanel", true)
		end)
	end
	if self.Remotes.RequestRefitInfo ~= nil then
		pcall(function()
			self.Remotes.RequestRefitInfo:FireServer()
		end)
	end
end

function GameplayOverlay:CloseRefitPanel()
	self.RefitFrame.Visible = false
	if self.Coordinator ~= nil then
		pcall(function()
			self.Coordinator:set("RefitPanel", false)
		end)
	end
end

function GameplayOverlay:_renderRefitPanel()
	local state = self.State.Refit
	if type(state) ~= "table" then
		self.RefitSummary.Text = "Loading refit counter…"
		return
	end
	self.RefitSummary.Text = string.format("Marks %d · Rank %d%s", tonumber(state.Marks) or 0, tonumber(state.CaptainRank) or 1, if state.CanPurchase == false then " · Refits unavailable while underway" else "")
	if self.RefitSail ~= nil then
		self.RefitSail.Visible = self.State.Phase == "Closed"
	end
	-- Remove old rows (keep Parchment children built earlier).
	for _, child in ipairs(self.RefitBody:GetChildren()) do
		if child.Name == "RefitRow" then
			child:Destroy()
		end
	end
	local order = state.Order or { "HullReinforcement", "SailHandling", "HarpoonWinch" }
	local refits = state.Refits or {}
	for idx, id in ipairs(order) do
		local info = refits[id]
		if type(info) == "table" then
			local level = tonumber(info.Level) or 0
			local maxLevel = tonumber(info.MaxLevel) or 3
			local row = makeFrame(self.RefitBody, "RefitRow", UDim2.new(0, 12, 0, 56 + (idx - 1) * 62), UDim2.new(1, -24, 0, 56), PAL.ParchmentDark, 0.25)
			addCorner(row, 6)
			makeLabel(row, "Name", string.format("%s  ·  Lv %d/%d", tostring(info.DisplayName or id), level, maxLevel), UDim2.new(0, 8, 0, 2), UDim2.new(1, -90, 0, 18), 13, PAL.Ink)
			local desc = tostring(info.Description or "")
			local nextCost = info.Costs and info.Costs[level + 1]
			local nextRank = info.RankRequired and info.RankRequired[level + 1]
			local sub = if level >= maxLevel then "MAX LEVEL" else string.format("Next: %d Marks · Rank %d", tonumber(nextCost) or 0, tonumber(nextRank) or 1)
			local descLabel = makeLabel(row, "Desc", desc .. "  " .. sub, UDim2.new(0, 8, 0, 21), UDim2.new(1, -92, 0, 33), 11, PAL.Muted)
			descLabel.TextWrapped = true
			descLabel.TextYAlignment = Enum.TextYAlignment.Top
			local buy = makeButton(row, "Buy", if level >= maxLevel then "MAX" else "BUY", UDim2.new(1, -76, 0, 13), UDim2.new(0, 68, 0, 30), 12, true)
			buy.Activated:Connect(function()
				if level >= maxLevel then
					return
				end
				if self.Remotes.RequestRefitPurchase ~= nil then
					pcall(function()
						self.Remotes.RequestRefitPurchase:FireServer(id)
					end)
				end
			end)
		end
	end
end

-- Debrief modal -----------------------------------------------------------------
function GameplayOverlay:_buildDebriefPanel(gui: ScreenGui)
	local frame, scale = makeModal(gui, "DebriefPanel", Vector2.new(430, 300))
	self.DebriefFrame = frame
	self.DebriefScale = scale
	local body = makeParchmentBody(frame)
	self.DebriefBody = body
	self.DebriefTitle = makeLabel(body, "Title", "VOYAGE COMPLETE", UDim2.new(0, 14, 0, 8), UDim2.new(1, -28, 0, 24), 19, PAL.Ink, Enum.TextXAlignment.Center)
	self.DebriefText = Instance.new("TextLabel")
	self.DebriefText.Name = "Summary"
	self.DebriefText.BackgroundTransparency = 1
	self.DebriefText.Position = UDim2.new(0, 16, 0, 38)
	self.DebriefText.Size = UDim2.new(1, -32, 0, 190)
	self.DebriefText.Font = Enum.Font.Garamond
	self.DebriefText.TextSize = 13
	self.DebriefText.TextWrapped = true
	self.DebriefText.TextXAlignment = Enum.TextXAlignment.Left
	self.DebriefText.TextYAlignment = Enum.TextYAlignment.Top
	self.DebriefText.TextColor3 = PAL.Ink
	self.DebriefText.Text = ""
	self.DebriefText.Parent = body
	self.DebriefText = self.DebriefText
	self.DebriefClose = makeButton(body, "Close", "CONTINUE", UDim2.new(0.5, -60, 1, -40), UDim2.new(0, 120, 0, 30), 13, true)
	self.DebriefClose.Activated:Connect(function()
		if self.Remotes.RequestContinueVoyage ~= nil then
			pcall(function()
				self.Remotes.RequestContinueVoyage:FireServer()
			end)
		end
		self.DebriefFrame.Visible = false
		if self.Coordinator ~= nil then
			pcall(function()
				self.Coordinator:set("Debrief", false)
			end)
		end
	end)
end

function GameplayOverlay:_showDebrief(payload: any)
	if type(payload) ~= "table" then
		return
	end
	local outcome = tostring(payload.Outcome or "Returned")
	self.DebriefTitle.Text = if outcome == "Returned" then "VOYAGE COMPLETE" elseif outcome == "SaveFailed" then "SAVE FAILED" else "RESCUED"
	local lines = {}
	if outcome == "SaveFailed" then
		table.insert(lines, tostring(payload.Message or "Reward saving failed; please rejoin or contact support."))
	else
		table.insert(lines, string.format("Outcome: %s", outcome))
		table.insert(lines, string.format("Marks earned: %d   ·   Captain XP: %d", tonumber(payload.MarksEarned) or 0, tonumber(payload.CaptainXPEarned) or 0))
		local cargo = payload.CargoSummary or {}
		table.insert(lines, string.format("Cargo returned: %d/%d units (est. %d Marks)", tonumber(cargo.UsedUnits) or 0, tonumber(cargo.MaxUnits) or 100, tonumber(cargo.EstimatedMarks) or 0))
		table.insert(lines, string.format("Monster: %s", tostring(payload.MonsterOutcome or "None")))
		table.insert(lines, string.format("Fish: %d caught · %d cooked", tonumber(payload.FishCaught) or 0, tonumber(payload.FishCooked) or 0))
		local discoveries = payload.NewDiscoveries
		if type(discoveries) == "table" then
			local found = {}
			local placeCat = self.Shared and self.Shared.POICatalog and self.Shared.POICatalog.Places or {}
			for _, id in ipairs(discoveries.Places or {}) do
				local place = placeCat[id]
				table.insert(found, (place and place.DisplayName) or tostring(id))
			end
			for _, id in ipairs(discoveries.Fish or {}) do
				table.insert(found, "Fish " .. tostring(id))
			end
			for _, id in ipairs(discoveries.Monsters or {}) do
				local name = if id == "Kraken" then "The Kraken" elseif id == "AbyssalSerpent" then "The Abyssal Serpent" else tostring(id)
				table.insert(found, name)
			end
			if #found > 0 then
				table.insert(lines, "New Atlas entries: " .. table.concat(found, ", "))
			end
		end
		local rankBefore = tonumber(payload.CaptainRankBefore)
		local profile = self.State.Profile
		local rankAfter = profile and tonumber(profile.CaptainRank) or nil
		if rankBefore ~= nil and rankAfter ~= nil and rankAfter > rankBefore then
			table.insert(lines, string.format("Captain Rank: %d → %d", rankBefore, rankAfter))
		end
		local refitCat = self.Shared and self.Shared.RefitCatalog
		local refitRules = self.Shared and self.Shared.RefitRules
		if outcome == "Returned" and type(profile) == "table" and refitCat ~= nil and refitRules ~= nil then
			for _, refitId in ipairs(refitCat.Order or {}) do
				local spec = refitCat.Refits and refitCat.Refits[refitId]
				if type(spec) == "table" then
					local level = 0
					if type(refitRules.CurrentLevel) == "function" then
						level = tonumber(refitRules.CurrentLevel(profile, refitId)) or 0
					end
					local maxLevel = tonumber(spec.MaxLevel) or 0
					if level < maxLevel then
						local nextLevel = level + 1
						local cost = tonumber(spec.Costs and spec.Costs[nextLevel]) or 0
						local reqRank = tonumber(spec.RankRequired and spec.RankRequired[nextLevel]) or 1
						local marks = tonumber(profile.Marks) or 0
						local rank = tonumber(profile.CaptainRank) or 1
						if rank < reqRank then
							table.insert(lines, string.format("Next refit: %s Lv%d — Rank %d required (%d Marks)", spec.DisplayName or refitId, nextLevel, reqRank, cost))
						elseif marks < cost then
							table.insert(lines, string.format("Next refit: %s Lv%d — %d Marks (%d short)", spec.DisplayName or refitId, nextLevel, cost, cost - marks))
						else
							table.insert(lines, string.format("Next refit available: %s Lv%d — %d Marks", spec.DisplayName or refitId, nextLevel, cost))
						end
						break
					end
				end
			end
		end
		if outcome ~= "Returned" then
			table.insert(lines, "Unbanked salvage was lost. Permanent rank, refits and Atlas discoveries remain.")
		end
		table.insert(lines, "Permanent rewards are saved to your captain profile.")
		table.insert(lines, "CONTINUE docks at the tunnel so you can refit, then sail the next voyage from the refit counter.")
	end
	self.DebriefText.Text = table.concat(lines, "\n")
	self.DebriefFrame.Visible = true
	if self.Coordinator ~= nil then
		pcall(function()
			self.Coordinator:set("Debrief", true)
		end)
	end
end

-- Atlas / Bestiary -------------------------------------------------------------
local ATLAS_TABS = { "Places", "Fish", "Monsters" }

function GameplayOverlay:_buildAtlasPanel(gui: ScreenGui)
	local button = Instance.new("TextButton")
	button.Name = "AtlasButton"
	button.Position = UDim2.new(0, 132, 0, 12 + TOP_BAR_INSET)
	button.Size = UDim2.new(0, 78, 0, 32)
	button.BackgroundColor3 = PAL.DarkWood
	button.BackgroundTransparency = 0.08
	button.BorderSizePixel = 0
	button.AutoButtonColor = true
	button.Font = Enum.Font.Garamond
	button.TextSize = 12
	button.TextColor3 = PAL.Gold
	button.Text = "ATLAS"
	button.Parent = gui
	addCorner(button, 8)
	addStroke(button, PAL.Brass, 1.2)
	self.AtlasButton = button

	local frame, scale = makeModal(gui, "AtlasPanelModal", Vector2.new(500, 340))
	self.AtlasFrame = frame
	self.AtlasScale = scale
	local body = makeParchmentBody(frame, 7)
	self.AtlasTitle = makeLabel(body, "Title", "ATLAS & BESTIARY", UDim2.new(0, 12, 0, 4), UDim2.new(1, -52, 0, 22), 17, PAL.Ink, Enum.TextXAlignment.Center)
	self.AtlasClose = makeButton(body, "Close", "X", UDim2.new(1, -36, 0, 5), UDim2.new(0, 26, 0, 22), 12, false)
	self.AtlasClose.TextColor3 = PAL.Ink
	self.AtlasTabs = {}
	for i, tabName in ipairs(ATLAS_TABS) do
		local tab = makeButton(body, "Tab" .. tabName, string.upper(tabName), UDim2.new(0, 12 + (i - 1) * 114, 0, 30), UDim2.new(0, 106, 0, 24), 12, false)
		tab.MouseButton1Click:Connect(function()
			self.AtlasTab = tabName
			self:_renderAtlasPanel()
		end)
		self.AtlasTabs[i] = tab
	end
	local bodyLabel = makeLabel(body, "Body", "", UDim2.new(0, 16, 0, 62), UDim2.new(1, -32, 1, -72), 12, PAL.Ink, Enum.TextXAlignment.Left)
	bodyLabel.TextWrapped = true
	bodyLabel.TextYAlignment = Enum.TextYAlignment.Top
	bodyLabel.TextXAlignment = Enum.TextXAlignment.Left
	bodyLabel.TextTruncate = Enum.TextTruncate.None
	self.AtlasBody = bodyLabel
	self.AtlasTab = "Places"

	button.MouseButton1Click:Connect(function()
		self:ToggleAtlasPanel()
	end)
	self.AtlasClose.MouseButton1Click:Connect(function()
		self:CloseAtlasPanel()
	end)
end

function GameplayOverlay:_renderAtlasPanel()
	if self.AtlasFrame == nil then
		return
	end
	local tab = self.AtlasTab or "Places"
	for i, tabName in ipairs(ATLAS_TABS) do
		local button = self.AtlasTabs[i]
		if button ~= nil then
			local active = tabName == tab
			button.BackgroundColor3 = if active then PAL.Brass else PAL.Parchment
			button.BackgroundTransparency = if active then 0.02 else 0.2
		end
	end
	local profile = self.State.Profile
	local atlas = if type(profile) == "table" and type(profile.Atlas) == "table" then profile.Atlas else {}
	local lines = {}
	if tab == "Places" then
		table.insert(lines, "PLACES")
		table.insert(lines, "")
		local catalog = self.Shared and self.Shared.POICatalog or nil
		local places = if type(catalog) == "table" and type(catalog.Places) == "table" then catalog.Places else {}
		local order = if type(catalog) == "table" and type(catalog.Order) == "table" then catalog.Order else { "StartingTunnel", "BrokenFleet", "LanternHouse" }
		local discovered = if type(atlas.DiscoveredPlaces) == "table" then atlas.DiscoveredPlaces else {}
		local foundCount = 0
		for _, id in ipairs(order) do
			local spec = places[id]
			local displayName = if type(spec) == "table" and spec.DisplayName ~= nil then tostring(spec.DisplayName) else tostring(id)
			local found = discovered[id] == true or id == "StartingTunnel"
			if found then
				foundCount += 1
			end
			table.insert(lines, string.format("%s  %s", if found then "[FOUND]" else "[     ]", displayName))
		end
		table.insert(lines, "")
		table.insert(lines, string.format("Places recorded: %d / %d", foundCount, #order))
	elseif tab == "Fish" then
		table.insert(lines, "FISH")
		table.insert(lines, "")
		local catalog = self.Shared and self.Shared.FishCatalog or nil
		local species = if type(catalog) == "table" and type(catalog.Species) == "table" then catalog.Species else {}
		local order = if type(catalog) == "table" and type(catalog.Order) == "table" then catalog.Order else {}
		local discovered = if type(atlas.DiscoveredFish) == "table" then atlas.DiscoveredFish else {}
		local foundCount = 0
		for _, id in ipairs(order) do
			local spec = species[id]
			local displayName = if type(spec) == "table" and spec.DisplayName ~= nil then tostring(spec.DisplayName) else tostring(id)
			local rarity = if type(spec) == "table" and spec.Rarity ~= nil then " · " .. tostring(spec.Rarity) else ""
			local found = discovered[id] == true
			if found then
				foundCount += 1
			end
			table.insert(lines, string.format("%s  %s%s", if found then "[FOUND]" else "[     ]", displayName, rarity))
		end
		table.insert(lines, "")
		table.insert(lines, string.format("Fish recorded: %d / %d", foundCount, #order))
	else
		table.insert(lines, "MONSTERS")
		table.insert(lines, "")
		local catalog = self.Shared and self.Shared.MonsterCatalog or nil
		local order = { "Kraken", "AbyssalSerpent" }
		local seen = if type(atlas.SeenMonsters) == "table" then atlas.SeenMonsters else {}
		local bestiary = if type(profile) == "table" and type(profile.Bestiary) == "table" then profile.Bestiary else {}
		local outcomes = if type(atlas.EncounterOutcomes) == "table" then atlas.EncounterOutcomes else {}
		local seenCount = 0
		for _, id in ipairs(order) do
			local spec = if type(catalog) == "table" and type(catalog.Get) == "function" then catalog.Get(id) else nil
			local entry = if type(bestiary[id]) == "table" then bestiary[id] else {}
			local displayName = if type(spec) == "table" and spec.DisplayName ~= nil then tostring(spec.DisplayName) else tostring(id)
			local found = seen[id] == true or entry.Seen == true
			if found then
				seenCount += 1
			end
			table.insert(lines, string.format("%s  %s", if found then "[FOUND]" else "[     ]", displayName))
			if found then
				local lastOutcome = outcomes[id]
				table.insert(lines, string.format("     Defeated %d · Driven off %d · Escaped %d%s", math.floor(tonumber(entry.Defeated) or 0), math.floor(tonumber(entry.DrivenOff) or 0), math.floor(tonumber(entry.Escaped) or 0), if lastOutcome ~= nil then " · Last: " .. tostring(lastOutcome) else ""))
			end
		end
		table.insert(lines, "")
		table.insert(lines, string.format("Monsters recorded: %d / %d", seenCount, #order))
	end
	self.AtlasBody.Text = table.concat(lines, "\n")
	local cam = Workspace.CurrentCamera
	local vp = if cam ~= nil and cam.ViewportSize ~= nil then cam.ViewportSize else Vector2.new(1280, 720)
	if self.AtlasScale ~= nil then
		self.AtlasScale.Scale = math.clamp((vp.X - 32) / 500, 0.72, 1)
	end
end

function GameplayOverlay:OpenAtlasPanel()
	if self.AtlasFrame == nil then
		return
	end
	self.AtlasFrame.Visible = true
	self:_renderAtlasPanel()
end

function GameplayOverlay:CloseAtlasPanel()
	if self.AtlasFrame ~= nil then
		self.AtlasFrame.Visible = false
	end
end

function GameplayOverlay:ToggleAtlasPanel()
	if self.AtlasFrame == nil then
		return
	end
	if self.AtlasFrame.Visible then
		self:CloseAtlasPanel()
	else
		self:OpenAtlasPanel()
	end
end

-- Readiness panel ---------------------------------------------------------------
function GameplayOverlay:_buildReadinessPanel(gui: ScreenGui)
	local frame = makeFrame(gui, "ReadinessPanel", UDim2.new(0, 12, 0, 52), UDim2.new(0, 236, 0, 80), PAL.DarkWood, 0.1)
	frame.Visible = false
	addCorner(frame, 8)
	addStroke(frame, PAL.Brass, 1.2)
	self.ReadinessFrame = frame
	self.ReadinessTitle = makeLabel(frame, "Title", "PRE-DEPARTURE", UDim2.new(0, 10, 0, 3), UDim2.new(1, -20, 0, 16), 11, PAL.Gold)
	self.ReadinessBody = makeLabel(frame, "Body", "", UDim2.new(0, 10, 0, 20), UDim2.new(1, -20, 0, 54), 10, PAL.Parchment)
	self.ReadinessBody.TextWrapped = true
	self.ReadinessBody.TextYAlignment = Enum.TextYAlignment.Top
end

function GameplayOverlay:_updateReadiness()
	local phase = tostring(Workspace:GetAttribute("TT_VoyagePhase") or self.State.Phase or "")
	local show = (phase == "TunnelPreparation" or phase == "Departing") and not self:_isModalOpen()
	if show and self.Coordinator ~= nil then
		local ok, state = pcall(function()
			return self.Coordinator:getState()
		end)
		if ok and type(state) == "table" and (state.Creel == true or state.Chart == true or state.PingWheel == true) then
			show = false
		end
	end
	self.ReadinessFrame.Visible = show
	if not show then
		return
	end
	local crew = 0
	local mode = "Solo"
	for _, p in ipairs(Players:GetPlayers()) do
		if p:GetAttribute("VoyageMode") == "Game" then
			crew += 1
		end
	end
	if crew > 1 then
		mode = "Crew"
	end
	local ship = Workspace:FindFirstChild("ExistingShip")
	local seats = ship and ship:FindFirstChild("Seats")
	local helmSeat = seats and seats:FindFirstChild("HelmSeat")
	local helmAssigned = helmSeat ~= nil and helmSeat:IsA("Seat") and helmSeat.Occupant ~= nil
	local cond = self.State.Condition or {}
	local hull = math.floor(tonumber(cond.HullHealth) or 100)
	local bilge = math.floor(tonumber(cond.BilgeWater) or 0)
	local ready = hull > 60 and bilge < 40
	local shipStatus = if ready then "ready" else "needs attention"
	if not ready and ShipConditionRules ~= nil then
		local view = ShipConditionRules.Summarize({ HullHealth = hull, BilgeWater = bilge, Leaks = cond.Leaks })
		shipStatus = string.format("needs attention (%s hull, %s bilge)", view.HullState, view.BilgeState)
	end
	local cargo = self.State.Cargo or {}
	local rawCount = tonumber(self.Player:GetAttribute("RawFishCount")) or #(self.State.Inventory.Raw or {})
	local cookedCount = tonumber(self.Player:GetAttribute("CookedFishCount")) or #(self.State.Inventory.Cooked or {})
	self.ReadinessBody.Text = string.format("Crew %d/%d · %s\nHelm: %s · Ship: %s\nCargo %d/%d · Fish raw %d / cooked %d", crew, 4, mode, if helmAssigned then "manned" else "unmanned", shipStatus, tonumber(cargo.UsedUnits) or 0, tonumber(cargo.MaxUnits) or 100, rawCount, cookedCount)
end

-- Remote wiring -----------------------------------------------------------------
-- Single Ship Systems panel (Rev3 7.2 / 39.3): solo helm access to every
-- essential ship action through server-validated RequestStationAction and
-- BrokenFleetTrapRequest remotes. Parchment/dark-wood/brass styling.
function GameplayOverlay:_buildShipSystemsPanel(gui: ScreenGui)
	local button = Instance.new("TextButton")
	button.Name = "ShipSystemsButton"
	button.Position = UDim2.new(0, 12, 0, 12 + TOP_BAR_INSET)
	button.Size = UDim2.new(0, 128, 0, 32)
	button.BackgroundColor3 = PAL.DarkWood
	button.BackgroundTransparency = 0.08
	button.BorderSizePixel = 0
	button.AutoButtonColor = true
	button.Font = Enum.Font.Garamond
	button.TextSize = 12
	button.TextColor3 = PAL.Gold
	button.Text = "SHIP SYSTEMS"
	button.Parent = gui
	addCorner(button, 8)
	addStroke(button, PAL.Brass, 1.2)
	self.ShipSystemsButton = button
	button.Activated:Connect(function()
		self:ToggleShipSystems()
	end)

	local frame, scale = makeModal(gui, "ShipSystemsPanel", Vector2.new(560, 452))
	self.ShipSystemsFrame = frame
	self.ShipSystemsScale = scale
	local body = makeParchmentBody(frame, 7)
	makeLabel(body, "Title", "SHIP SYSTEMS", UDim2.new(0, 12, 0, 4), UDim2.new(1, -56, 0, 22), 17, PAL.Ink, Enum.TextXAlignment.Center)
	local close = makeButton(body, "Close", "X", UDim2.new(1, -36, 0, 5), UDim2.new(0, 26, 0, 22), 12, false)
	self.ShipSystemsClose = close
	close.Activated:Connect(function()
		self:CloseShipSystems()
	end)
	self.ShipSystemsStatus = makeLabel(body, "Status", "", UDim2.new(0, 12, 0, 26), UDim2.new(1, -24, 0, 16), 11, PAL.Muted)

	local left = makeFrame(body, "LeftColumn", UDim2.new(0, 10, 0, 46), UDim2.new(0, 258, 0, 384), PAL.ParchmentDark, 0.45)
	addCorner(left, 6)
	local right = makeFrame(body, "RightColumn", UDim2.new(0, 280, 0, 46), UDim2.new(0, 258, 0, 384), PAL.ParchmentDark, 0.45)
	addCorner(right, 6)

	local function sectionLabel(parent, text, y)
		return makeLabel(parent, "Section_" .. text, text, UDim2.new(0, 10, 0, y), UDim2.new(1, -20, 0, 14), 11, PAL.DarkWood)
	end
	local function smallStatus(parent, name, y, h)
		local l = makeLabel(parent, name, "", UDim2.new(0, 10, 0, y), UDim2.new(1, -20, 0, h or 16), 10, PAL.Ink)
		l.TextWrapped = true
		l.TextYAlignment = Enum.TextYAlignment.Top
		return l
	end
	local function buttonAt(parent, name, text, x, y, w, h, cb, accent)
		local b = makeButton(parent, name, text, UDim2.new(0, x, 0, y), UDim2.new(0, w, 0, h or 26), 11, accent)
		b.Activated:Connect(function()
			pcall(cb)
		end)
		return b
	end

	-- Left column: sails / anchor / bilge & repair / galley & nav / fishing ----
	sectionLabel(left, "SAILS", 4)
	self.ShipSystemsTrimLabel = smallStatus(left, "TrimStatus", 19)
	buttonAt(left, "ForeTrimMinus", "FORE −", 8, 38, 116, 26, function() self:_sendStation("ForeSailTrim", "Decrease") end, false)
	buttonAt(left, "ForeTrimPlus", "FORE +", 132, 38, 116, 26, function() self:_sendStation("ForeSailTrim", "Increase") end, true)
	buttonAt(left, "MainTrimMinus", "MAIN −", 8, 68, 116, 26, function() self:_sendStation("MainSailTrim", "Decrease") end, false)
	buttonAt(left, "MainTrimPlus", "MAIN +", 132, 68, 116, 26, function() self:_sendStation("MainSailTrim", "Increase") end, true)
	buttonAt(left, "CenterTrim", "CENTER TRIM", 8, 98, 240, 26, function() self:_sendStation("MainSailTrim", "Set") end, false)

	sectionLabel(left, "ANCHOR", 130)
	self.ShipSystemsAnchorBtn = buttonAt(left, "AnchorToggle", "LOWER ANCHOR", 8, 146, 116, 26, function() self:_sendStation("AnchorWindlass", "Toggle") end, true)
	self.ShipSystemsAnchorLabel = smallStatus(left, "AnchorStatus", 146)
	self.ShipSystemsAnchorLabel.Position = UDim2.new(0, 130, 0, 146)
	self.ShipSystemsAnchorLabel.Size = UDim2.new(0, 116, 0, 26)

	sectionLabel(left, "BILGE & REPAIRS", 178)
	buttonAt(left, "PumpBilge", "PUMP", 8, 194, 76, 26, function() self:_sendStation("BilgePump", "Pump") end, true)
	buttonAt(left, "RepairPort", "PORT", 90, 194, 76, 26, function() self:_sendStation("RepairPointPort", "Repair") end, false)
	buttonAt(left, "RepairStarboard", "STBD", 172, 194, 76, 26, function() self:_sendStation("RepairPointStarboard", "Repair") end, false)
	self.ShipSystemsHullLabel = smallStatus(left, "HullStatus", 222)

	sectionLabel(left, "GALLEY & NAVIGATION", 244)
	buttonAt(left, "OpenGalley", "GALLEY FOOD", 8, 260, 114, 26, function()
		self:CloseShipSystems()
		self:OpenCookingPanel()
	end, false)
	buttonAt(left, "OpenChart", "OPEN CHART", 126, 260, 122, 26, function()
		self:CloseShipSystems()
		if type(self.Hooks.OpenChart) == "function" then
			self.Hooks.OpenChart()
		end
	end, false)
	self.ShipSystemsGalleyLabel = smallStatus(left, "GalleyStatus", 290, 30)

	sectionLabel(left, "FISHING", 322)
	buttonAt(left, "FishingRail", "FISHING RAIL", 8, 338, 240, 26, function()
		self:CloseShipSystems()
		self:_requestFishingCast()
	end, false)
	self.ShipSystemsFishingLabel = smallStatus(left, "FishingStatus", 366, 16)

	-- Right column: cargo & hatch / Broken Fleet trap ---------------------------
	sectionLabel(right, "CARGO & HATCH", 4)
	buttonAt(right, "CheckHold", "CHECK HOLD", 8, 22, 112, 26, function() self:_sendStation("CargoHatch", "Check") end, false)
	self.ShipSystemsHatchBtn = buttonAt(right, "ToggleHatch", "SECURE HATCH", 124, 22, 126, 26, function() self:_sendStation("CargoHatch", "Toggle") end, true)
	self.ShipSystemsCargoLabel = smallStatus(right, "CargoStatus", 50, 16)
	buttonAt(right, "SalvageSearch", "SEARCH NEAREST WRECK", 8, 68, 242, 22, function() self:_searchNearestSalvage() end, false)

	sectionLabel(right, "BROKEN FLEET TRAP", 94)
	self.ShipSystemsTrapLabel = smallStatus(right, "TrapStatus", 110, 40)
	self.ShipSystemsTrapDeploy = buttonAt(right, "TrapDeployLure", "DEPLOY LURE", 8, 152, 118, 26, function() self:_sendTrap("DeployLure") end, true)
	self.ShipSystemsTrapPort = buttonAt(right, "TrapRaisePort", "RAISE PORT CHAIN", 132, 152, 118, 26, function() self:_sendTrap("RaisePortChain") end, true)
	self.ShipSystemsTrapStarboard = buttonAt(right, "TrapRaiseStarboard", "RAISE STBD CHAIN", 8, 182, 118, 26, function() self:_sendTrap("RaiseStarboardChain") end, true)
	self.ShipSystemsTrapRelease = buttonAt(right, "TrapRelease", "RELEASE TRAP", 132, 182, 118, 26, function() self:_sendTrap("ReleaseTrap") end, false)
	self.ShipSystemsTrapWinchOn = buttonAt(right, "TrapWinchStart", "WINCH ON", 8, 212, 118, 26, function() self:_sendTrap("WinchTensionStart") end, true)
	self.ShipSystemsTrapWinchOff = buttonAt(right, "TrapWinchStop", "WINCH OFF", 132, 212, 118, 26, function() self:_sendTrap("WinchTensionStop") end, false)
	self.ShipSystemsTrapCollect = buttonAt(right, "TrapCollect", "COLLECT SPECIMEN", 8, 242, 242, 28, function() self:_sendTrap("CollectSpecimen") end, true)
	local trapBar, trapFill = makeBar(right, "TrapTensionBar", UDim2.new(0, 8, 0, 278), UDim2.new(0, 242, 0, 10), PAL.Teal)
	self.ShipSystemsTrapBarTrack = trapBar
	self.ShipSystemsTrapBarFill = trapFill
	self.ShipSystemsTrapTensionLabel = smallStatus(right, "TrapTensionLabel", 292, 16)
	local trapHelp = makeLabel(right, "TrapHelp", "Solo helm actions are server-validated. Tension decays when untended; the monster escapes at zero tension or timer end.", UDim2.new(0, 10, 0, 312), UDim2.new(1, -20, 0, 54), 9, PAL.Muted)
	trapHelp.TextWrapped = true
	trapHelp.TextYAlignment = Enum.TextYAlignment.Top

	self.ShipSystemsFrame.Visible = false
end

function GameplayOverlay:_setControlEnabled(button: TextButton?, enabled: boolean)
	if button == nil then
		return
	end
	button.Active = enabled
	button.AutoButtonColor = enabled
	button.TextTransparency = if enabled then 0 else 0.55
	button.BackgroundTransparency = if enabled then 0.02 else 0.45
end

function GameplayOverlay:_searchNearestSalvage()
	local ship = Workspace:FindFirstChild("ExistingShip")
	local root = ship ~= nil and (ship.PrimaryPart or ship:FindFirstChild("ShipRoot")) or nil
	if root == nil then
		root = self:_characterRoot()
	end
	if root == nil then
		self:ShowToast("Salvage", "No ship position available.", "warning")
		return
	end
	local origin = root.Position
	local bestId, bestDist = nil, math.huge
	for _, inst in ipairs(CollectionService:GetTagged("TT_SalvageNode")) do
		if inst:IsA("BasePart") and inst:IsDescendantOf(Workspace) and inst:GetAttribute("OpenedBySession") == nil then
			local nodeId = inst:GetAttribute("NodeId")
			if type(nodeId) == "string" and nodeId ~= "" then
				local d = (origin - inst.Position).Magnitude
				if d <= 38 and d < bestDist then
					bestDist = d
					bestId = nodeId
				end
			end
		end
	end
	if bestId == nil then
		self:ShowToast("Salvage", "No unopened wreck within reach; steer closer to a wreck cache.", "info")
		return
	end
	if self.Remotes ~= nil and self.Remotes.RequestSalvageSearch ~= nil then
		pcall(function()
			self.Remotes.RequestSalvageSearch:FireServer(bestId)
		end)
	end
end

function GameplayOverlay:_sendTrap(action: string, payload: any?)
	local remote = self.Remotes ~= nil and self.Remotes.BrokenFleetTrapRequest or nil
	if remote == nil or type(remote.FireServer) ~= "function" then
		self:ShowToast("Broken Fleet Trap", "Trap control unavailable.", "warning")
		return
	end
	pcall(function()
		if payload ~= nil then
			remote:FireServer(action, payload)
		else
			remote:FireServer(action)
		end
	end)
end

function GameplayOverlay:_applyTrapPayload(payload: any)
	if type(payload) ~= "table" then
		return
	end
	local trap = self.State.Trap
	local state = payload.TrapState or payload.State
	if type(state) == "string" and state ~= "" then
		trap.State = state
	end
	if payload.PortChainReady ~= nil then
		trap.PortChainReady = payload.PortChainReady == true
	end
	if payload.StarboardChainReady ~= nil then
		trap.StarboardChainReady = payload.StarboardChainReady == true
	end
	if type(payload.TensionProgress) == "number" then
		trap.TensionProgress = math.clamp(payload.TensionProgress, 0, 100)
	end
	if type(payload.HoldRemaining) == "number" then
		trap.HoldRemaining = math.max(0, payload.HoldRemaining)
	end
	if type(payload.LureExpiresAt) == "number" then
		trap.LureExpiresAt = payload.LureExpiresAt
	end
	if payload.MonsterId ~= nil then
		trap.MonsterId = payload.MonsterId
	end
	if payload.LastFailure ~= nil then
		trap.LastFailure = payload.LastFailure
	end
end

function GameplayOverlay:OpenShipSystems()
	if self.ShipSystemsFrame == nil or self.ShipSystemsFrame.Visible then
		return
	end
	self.ShipSystemsFrame.Visible = true
	if self.Coordinator ~= nil then
		pcall(function()
			self.Coordinator:set("ShipSystemsPanel", true)
		end)
	end
	self:_refreshShipSystems()
end

function GameplayOverlay:CloseShipSystems()
	if self.ShipSystemsFrame == nil then
		return
	end
	self.ShipSystemsFrame.Visible = false
	if self.Coordinator ~= nil then
		pcall(function()
			self.Coordinator:set("ShipSystemsPanel", false)
		end)
	end
end

function GameplayOverlay:ToggleShipSystems()
	if self.ShipSystemsFrame ~= nil and self.ShipSystemsFrame.Visible then
		self:CloseShipSystems()
	else
		self:OpenShipSystems()
	end
end

function GameplayOverlay:_refreshShipSystems()
	if self.ShipSystemsFrame == nil then
		return
	end
	local root = self:_shipRoot()
	local cond = self.State.Condition or {}
	local hull = math.floor(tonumber(cond.HullHealth) or 100)
	local bilge = math.floor(tonumber(cond.BilgeWater) or 0)
	local anchor = tostring(self.State.Anchor or "Raised")
	local anchorLoad = root ~= nil and tonumber(root:GetAttribute("TT_AnchorLoad")) or 0
	local trim = root ~= nil and tonumber(root:GetAttribute("StationSailTrim")) or 0
	local trimPct = math.floor(math.clamp(trim, -1, 1) * 100 + 0.5)
	local hatchSecured = self.State.HatchesSecured == true
	local phase = tostring(self.State.Phase or "")
	local helm = self:_isHelmActive()
	if self.ShipSystemsStatus ~= nil then
		self.ShipSystemsStatus.Text = string.format(
			"Phase: %s  ·  %s  ·  Hold %d/%d units  ·  Raw fish %d",
			phase,
			if helm then "HELM SEATED" else "DECK / STATION ACCESS",
			math.floor(tonumber(self.State.Cargo and self.State.Cargo.UsedUnits) or 0),
			math.floor(tonumber(self.State.Cargo and self.State.Cargo.MaxUnits) or 100),
			#(if self.State.Inventory ~= nil and type(self.State.Inventory.Raw) == "table" then self.State.Inventory.Raw else {})
		)
	end
	if self.ShipSystemsTrimLabel ~= nil then
		self.ShipSystemsTrimLabel.Text = string.format("Trim %+d%%  ·  use FORE/MAIN buttons or CENTER", trimPct)
	end
	if self.ShipSystemsAnchorBtn ~= nil then
		self.ShipSystemsAnchorBtn.Text = if anchor == "Raised" then "LOWER ANCHOR" else "RAISE ANCHOR"
	end
	if self.ShipSystemsAnchorLabel ~= nil then
		self.ShipSystemsAnchorLabel.Text = string.format("%s · load %d%%", anchor, math.floor(math.clamp(anchorLoad, 0, 1) * 100 + 0.5))
	end
	if self.ShipSystemsHullLabel ~= nil then
		if ShipConditionRules ~= nil then
			local view = ShipConditionRules.Summarize({
				HullHealth = hull,
				BilgeWater = bilge,
				Leaks = cond.Leaks,
				HatchesSecured = self.State.HatchesSecured == true,
			})
			local leakPart = if view.UnpatchedCount > 0
				then string.format("%d leak (%s)", view.UnpatchedCount, view.ZoneText)
				else "No leaks"
			self.ShipSystemsHullLabel.Text = string.format("Hull %d%% %s · Bilge %d%% %s · %s", hull, view.HullState, bilge, view.BilgeState, leakPart)
		else
			local leakCount = 0
			for _, leak in ipairs(type(cond.Leaks) == "table" and cond.Leaks or {}) do
				if type(leak) == "table" and leak.IsPatched ~= true then
					leakCount += 1
				end
			end
			self.ShipSystemsHullLabel.Text = string.format("Hull %d%% · Bilge %d%% · %d unpatched leak(s)", hull, bilge, leakCount)
		end
	end
	if self.ShipSystemsGalleyLabel ~= nil then
		local cooking = self.State.Cooking
		local cookState = if type(cooking) == "table" then tostring(cooking.State or "Idle") else "Idle"
		self.ShipSystemsGalleyLabel.Text = string.format("Cooker: %s  ·  Cook 30s at the galley or from the helm panel.", cookState)
	end
	if self.ShipSystemsFishingLabel ~= nil then
		self.ShipSystemsFishingLabel.Text = "Cast from the helm panel; slow below 8 studs/s. F/click fights, C cancels."
	end
	if self.ShipSystemsCargoLabel ~= nil then
		if ShipConditionRules ~= nil then
			local deck = ShipConditionRules.DeckStatus(hatchSecured, bilge)
			self.ShipSystemsCargoLabel.Text = string.format("Hatch: %s · %s", if hatchSecured then "SECURED" else "OPEN", if deck.HighRisk then "DOWNFLOOD RISK — secure it" elseif hatchSecured then "no downflooding" else "secure before heavy seas")
		else
			self.ShipSystemsCargoLabel.Text = string.format("Hatch: %s", if hatchSecured then "SECURED" else "OPEN")
		end
	end
	if self.ShipSystemsHatchBtn ~= nil then
		self.ShipSystemsHatchBtn.Text = if hatchSecured then "OPEN HATCH" else "SECURE HATCH"
	end

	local trap = self.State.Trap
	local ts = tostring(trap.State or "Unavailable")
	local now = Workspace:GetServerTimeNow()
	local lureRemain = if trap.LureExpiresAt ~= nil and trap.LureExpiresAt > now then math.ceil(trap.LureExpiresAt - now) else 0
	local statusParts = { "State: " .. ts }
	if trap.MonsterId ~= nil and trap.MonsterId ~= "" then
		table.insert(statusParts, "Monster: " .. tostring(trap.MonsterId))
	end
	table.insert(statusParts, "Port chain: " .. (if trap.PortChainReady then "RAISED" else "down"))
	table.insert(statusParts, "Stbd chain: " .. (if trap.StarboardChainReady then "RAISED" else "down"))
	if lureRemain > 0 then
		table.insert(statusParts, string.format("Lure: %ds", lureRemain))
	end
	if trap.LastFailure ~= nil and trap.LastFailure ~= "" then
		table.insert(statusParts, "Last: " .. tostring(trap.LastFailure))
	end
	if self.ShipSystemsTrapLabel ~= nil then
		self.ShipSystemsTrapLabel.Text = table.concat(statusParts, "  ·  ")
	end
	local tension = math.clamp(tonumber(trap.TensionProgress) or 0, 0, 100)
	if self.ShipSystemsTrapBarFill ~= nil then
		self.ShipSystemsTrapBarFill.Size = UDim2.fromScale(math.max(0.01, tension / 100), 1)
	end
	if self.ShipSystemsTrapTensionLabel ~= nil then
		self.ShipSystemsTrapTensionLabel.Text = string.format("Tension %.0f / 80 hold  ·  remaining %.0fs", tension, math.max(0, tonumber(trap.HoldRemaining) or 0))
	end

	local trapActive = ts == "LureDeployed" or ts == "MonsterApproaching" or ts == "TrapWindow"
		or ts == "PortChainRaised" or ts == "StarboardChainRaised" or ts == "Tensioning"
		or ts == "Restrained" or ts == "SpecimenWindow"
	local chainWindow = ts == "TrapWindow" or ts == "PortChainRaised" or ts == "StarboardChainRaised"
	self:_setControlEnabled(self.ShipSystemsTrapDeploy, ts == "Ready")
	self:_setControlEnabled(self.ShipSystemsTrapPort, chainWindow and trap.PortChainReady ~= true)
	self:_setControlEnabled(self.ShipSystemsTrapStarboard, chainWindow and trap.StarboardChainReady ~= true)
	self:_setControlEnabled(self.ShipSystemsTrapWinchOn, ts == "Tensioning")
	self:_setControlEnabled(self.ShipSystemsTrapWinchOff, ts == "Tensioning")
	self:_setControlEnabled(self.ShipSystemsTrapCollect, ts == "SpecimenWindow")
	self:_setControlEnabled(self.ShipSystemsTrapRelease, trapActive)
end

function GameplayOverlay:_connectRemotes()
	local R = self.Remotes
	if R == nil then
		return
	end
	local function on(name: string, key: string, cb: (any) -> ())
		local remote = R[name]
		if remote ~= nil and remote.OnClientEvent ~= nil then
			remote.OnClientEvent:Connect(function(payload)
				pcall(function()
					cb(payload)
				end)
			end)
		end
	end
	on("HungerUpdate", "HungerUpdate", function(value)
		if type(value) == "number" and value == value then
			self.State.Hunger = math.clamp(value, 0, 100)
			self:_refreshStatus()
		end
	end)
	on("CargoUpdate", "CargoUpdate", function(summary)
		if type(summary) == "table" then
			self.State.Cargo = summary
			self:_refreshStatus()
		end
	end)
	on("ProfileUpdate", "ProfileUpdate", function(profile)
		if type(profile) == "table" then
			self.State.Profile = profile
			self:_refreshStatus()
			if self.AtlasFrame ~= nil and self.AtlasFrame.Visible then
				self:_renderAtlasPanel()
			end
		end
	end)
	on("InventoryUpdate", "InventoryUpdate", function(summary)
		if type(summary) == "table" then
			self.State.Inventory = summary
			self:_refreshCookingPresentation()
		end
	end)
	on("ShipCondition", "ShipCondition", function(payload)
		if type(payload) == "table" then
			self.State.Condition = payload
			self:_refreshStatus()
		end
	end)
	on("AnchorState", "AnchorState", function(payload)
		if type(payload) == "table" and type(payload.State) == "string" then
			self.State.Anchor = payload.State
			self:_refreshStatus()
			self.State.LastStationId = nil
		end
	end)
	on("VoyagePhaseChanged", "VoyagePhaseChanged", function(payload)
		if type(payload) == "table" then
			self.State.Phase = tostring(payload.Phase or self.State.Phase)
			self.State.LastStationId = nil
			if self.State.Phase == "Debrief" or self.State.Phase == "Aborted" or self.State.Phase == "Closed" then
				if self.CookingFrame.Visible then
					self:CloseCookingPanel()
				end
				if self.State.Phase ~= "Closed" and self.RefitFrame.Visible then
					self:CloseRefitPanel()
				end
				if self.ShipSystemsFrame ~= nil and self.ShipSystemsFrame.Visible then
					self:CloseShipSystems()
				end
			end
			if self.State.Phase == "ActiveVoyage" or self.State.Phase == "TunnelPreparation" or self.State.Phase == "Departing" or self.State.Phase == "AwaitingValidatedPlayers" or self.State.Phase == "ReturningToTunnel" or self.State.Phase == "MonsterEncounter" then
				if self.CookingFrame.Visible then
					self:CloseCookingPanel()
				end
				if self.RefitFrame.Visible then
					self:CloseRefitPanel()
				end
			end
			if self.State.Phase ~= "Debrief" and self.DebriefFrame.Visible then
				self.DebriefFrame.Visible = false
				if self.Coordinator ~= nil then
					pcall(function()
						self.Coordinator:set("Debrief", false)
					end)
				end
			end
		end
	end)
	on("CookingState", "CookingState", function(payload)
		if type(payload) ~= "table" then
			return
		end
		local event = tostring(payload.Event or "")
		local state = tostring(payload.State or "")
		if event == "Rejected" then
			local reason = tostring(payload.Reason or "")
			self:ShowToast("Galley cooker", self:_cookingRejectText(reason), "warning")
			self.CookerActionPendingUntil = 0
			self:_refreshCookingPresentation()
			return
		end
		self.CookingStateReceived = true
		if state == "Cooking" or state == "Ready" then
			self.State.Cooking = payload
		elseif state == "Idle" then
			self.State.Cooking = nil
		end
		local localId = self.Player.UserId
		if event == "Placed" then
			self.CookerActionPendingUntil = 0
		elseif event == "Ready" then
			self.CookerActionPendingUntil = 0
			if tonumber(payload.CookOwner) == localId then
				self:ShowToast("Fish ready", "Press E at the galley cooker to claim your fish.", "success")
			end
		elseif event == "Claimed" then
			self.CookerActionPendingUntil = 0
			if tonumber(payload.ActorUserId) == localId then
				local fish = if type(payload.CookedFish) == "table" then payload.CookedFish else {}
				self:ShowToast(
					"Cooked fish claimed",
					string.format("%s (%s) added to your food.", tostring(fish.DisplayName or fish.SpeciesId or "Fish"), tostring(fish.Rarity or "Common")),
					"success"
				)
			end
		elseif event == "Settled" then
			self.CookerActionPendingUntil = 0
			if tonumber(payload.CookOwner) == localId then
				local reason = tostring(payload.Reason or "VoyageEnded")
				local body = if reason == "OwnerAway"
					then "Your finished fish was moved to your food store while you were away."
					elseif reason == "Disconnected"
						then "Your fish was settled when you disconnected."
						else "Your fish was settled as the voyage ended."
				self:ShowToast("Cooker settled", body, "info")
			end
		end
		self:_refreshCookingPresentation()
	end)
	on("EatResult", "EatResult", function(payload)
		if type(payload) ~= "table" then
			return
		end
		if payload.Success == true then
			self.State.Hunger = math.clamp(tonumber(payload.Hunger) or self.State.Hunger, 0, 100)
			self:_refreshStatus()
			self:ShowToast("Hunger restored", string.format("+%d hunger (%s)", tonumber(payload.Restored) or 0, tostring(payload.Rarity or "Common")), "success")
		else
			self:ShowToast("Cannot eat", tostring(payload.Reason or "unavailable"), "warning")
		end
	end)
	on("RefitState", "RefitState", function(state)
		if type(state) == "table" then
			self.State.Refit = state
			if self.RefitFrame.Visible then
				self:_renderRefitPanel()
			end
		end
	end)
	on("RefitPurchaseResult", "RefitPurchaseResult", function(payload)
		if type(payload) ~= "table" then
			return
		end
		if payload.Success == true then
			self:ShowToast("Refit installed", string.format("%s → level %d (next voyage)", tostring(payload.RefitId or "Refit"), tonumber(payload.NewLevel) or 1), "success")
		else
			self:ShowToast("Refit unavailable", tostring(payload.Message or "Purchase rejected"), "warning")
		end
		if self.RefitFrame.Visible and R.RequestRefitInfo ~= nil then
			pcall(function()
				R.RequestRefitInfo:FireServer()
			end)
		end
	end)
	on("SalvageSearchState", "SalvageSearchState", function(payload)
		if type(payload) ~= "table" then
			return
		end
		local st = tostring(payload.State or "")
		if st == "Searching" then
			self.State.Search = {
				NodeId = payload.NodeId,
				StartedAt = Workspace:GetServerTimeNow(),
				Duration = math.clamp(tonumber(payload.Duration) or 3, 1, 8),
			}
			self.SalvageFrame.Visible = true
			self.SalvageLabel.Text = "SEARCHING SALVAGE…"
			self.PromptFrame.Visible = false
		elseif st == "Cancelled" then
			self.State.Search = nil
			self.SalvageFrame.Visible = false
			self.State.LastStationId = nil
			if type(payload.Reason) == "string" and payload.Reason ~= "" then
				self:ShowToast("Search cancelled", payload.Reason, "warning")
			end
		elseif st == "NodeOpened" then
			self.State.Search = nil
			self.SalvageFrame.Visible = false
		end
	end)
	on("SalvageSearchResult", "SalvageSearchResult", function(payload)
		if type(payload) ~= "table" then
			return
		end
		if payload.Success == true then
			local parts = {}
			for itemId, count in pairs(payload.Loot or {}) do
				table.insert(parts, string.format("%s x%d", tostring(itemId), tonumber(count) or 1))
			end
			self:ShowToast("Salvage recovered", #parts > 0 and table.concat(parts, ", ") or tostring(payload.Message or "Added to cargo"), "success")
			self.State.Search = nil
			self.SalvageFrame.Visible = false
		else
			self:ShowToast("Search failed", tostring(payload.Message or "No salvage recovered"), "warning")
			self.State.Search = nil
			self.SalvageFrame.Visible = false
		end
		self.State.LastStationId = nil
	end)
	on("VoyageDebrief", "VoyageDebrief", function(payload)
		self:_showDebrief(payload)
	end)
	on("SeaEventNotice", "SeaEventNotice", function(payload)
		if type(payload) ~= "table" then
			return
		end
		local kind = if payload.Kind == "EventRecovered" then "success" elseif payload.Kind == "POI" then "success" else "info"
		self:ShowToast(tostring(payload.Title or "Notice"), tostring(payload.Body or ""), kind)
	end)
	on("MonsterNotice", "MonsterNotice", function(payload)
		if type(payload) ~= "table" then
			return
		end
		local kind = tostring(payload.Kind or "")
		if kind == "Reveal" then
			self.State.Monster = {
				Active = true,
				Id = payload.MonsterId,
				Phase = "Approaching",
				Health = tonumber(payload.Health) or 100,
				MaxHealth = tonumber(payload.MaxHealth) or 100,
				Vulnerable = false,
				AttackSide = nil,
				Objective = payload.Objective,
			}
			self:ShowToast(tostring(payload.Title or "Monster!"), tostring(payload.Body or ""), "warning")
		elseif kind == "AttackWarning" then
			self.State.Monster.Phase = "Attacking"
			self.State.Monster.Vulnerable = false
			self.State.Monster.AttackSide = payload.Side
			self.State.Monster.Objective = payload.Objective
			self:ShowToast(tostring(payload.Title or "Attack incoming"), tostring(payload.Body or ""), "warning")
		elseif kind == "Vulnerable" then
			self.State.Monster.Phase = "VulnerableWindow"
			self.State.Monster.Vulnerable = true
			self.State.Monster.AttackSide = nil
			self.State.Monster.Objective = payload.Objective or self.State.Monster.Objective
			self.State.Monster.Health = tonumber(payload.Health) or self.State.Monster.Health
			self.State.Monster.MaxHealth = tonumber(payload.MaxHealth) or self.State.Monster.MaxHealth
			self:ShowToast(tostring(payload.Title or "Weak point exposed!"), tostring(payload.Body or ""), "action")
		elseif kind == "Resolved" then
			self.State.Monster.Active = false
			self.State.Monster.AttackSide = nil
			self.State.Monster.Outcome = payload.Outcome
			self:ShowToast(tostring(payload.Title or "Encounter resolved"), tostring(payload.Body or ""), if payload.Outcome == "Defeated" then "success" else "info")
		elseif kind == "Clue" then
			self:ShowToast(tostring(payload.Title or "Something stirs"), tostring(payload.Body or ""), "warning")
		end
		self:_refreshMonsterHud()
	end)
	on("StationResult", "StationResult", function(payload)
		if type(payload) ~= "table" then
			return
		end
		if payload.Success == true then
			if payload.Message ~= nil and payload.Message ~= "" then
				self:ShowToast(tostring(payload.StationId or "Station"), tostring(payload.Message), "info")
			end
		else
			self:ShowToast("Interaction failed", tostring(payload.Message or "Unavailable"), "warning")
		end
	end)
	on("HarpoonResult", "HarpoonResult", function(payload)
		if type(payload) ~= "table" then
			return
		end
		if payload.Success == true then
			self.State.Monster.Health = tonumber(payload.Health) or self.State.Monster.Health
			self.State.Monster.MaxHealth = tonumber(payload.MaxHealth) or self.State.Monster.MaxHealth
			self:_refreshMonsterHud()
			self:ShowToast("Harpoon hit", tostring(payload.Message or "Hit!"), "success")
		else
			self:ShowToast("Harpoon", tostring(payload.Message or "No shot"), "warning")
		end
	end)
	on("BrokenFleetTrapState", "BrokenFleetTrapState", function(payload)
		self:_applyTrapPayload(payload)
		if self.ShipSystemsFrame ~= nil and self.ShipSystemsFrame.Visible then
			self:_refreshShipSystems()
		end
	end)
	on("BrokenFleetTrapResult", "BrokenFleetTrapResult", function(payload)
		if type(payload) ~= "table" then
			return
		end
		self:_applyTrapPayload(payload)
		local ok = payload.Success == true
		local msg = tostring(payload.Message or payload.Reason or (if ok then "Trap action accepted" else "Trap action rejected"))
		self:ShowToast("Broken Fleet Trap", msg, if ok then "info" else "warning")
		if self.ShipSystemsFrame ~= nil and self.ShipSystemsFrame.Visible then
			self:_refreshShipSystems()
		end
	end)
end

-- Update loop -------------------------------------------------------------------
function GameplayOverlay:Update(dt: number)
	local now = Workspace:GetServerTimeNow()
	local cam = Workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local cstate = if self.Coordinator ~= nil then self.Coordinator:getState() else {}
	if cstate.Creel == true and self.Toast.Visible then
		self.Toast.Visible = false
	elseif self.PendingToast ~= nil and cstate.Creel ~= true then
		local queued = self.PendingToast
		self.PendingToast = nil
		self:ShowToast(queued.title, queued.body, queued.kind)
	end
	local safeHeight = math.max(120, vp.Y - 2 * TOP_BAR_INSET - 16)
	local scaleFactor = math.clamp(math.min((vp.X - 24) / 430, safeHeight / 330), 0.68, 1)
	self.CookingScale.Scale = scaleFactor
	self.RefitScale.Scale = scaleFactor
	self.DebriefScale.Scale = scaleFactor
	if self.ShipSystemsScale ~= nil then
		self.ShipSystemsScale.Scale = math.clamp(math.min((vp.X - 24) / 560, safeHeight / 452), 0.55, 1)
	end
	local portrait = vp.Y > vp.X * 1.15
	if portrait then
		-- Clear the top status strip, Creel button and CHART/CREW buttons.
		self.Toast.Position = UDim2.new(0.5, 0, 0, 142)
		self.ToastScale.Scale = math.clamp((vp.X - 24) / 420, 0.74, 1)
	elseif vp.X < 950 then
		-- Keep the centered toast clear of the right-hand buttons on tablet
		-- landscape and narrow desktop windows.
		self.Toast.Position = UDim2.new(0.5, 0, 0, 86)
		self.ToastScale.Scale = math.clamp((vp.X - 500) / 420, 0.68, 1)
	else
		self.Toast.Position = UDim2.new(0.5, 0, 0, 86)
		self.ToastScale.Scale = math.clamp((vp.X - 24) / 420, 0.74, 1)
	end
	self.MonsterFrame.Size = UDim2.new(0, math.clamp(vp.X - 24, 220, 330), 0, 42)

	if self.Toast.Visible and now >= (self.State.ToastUntil or 0) then
		self.Toast.Visible = false
	end
	if self.State.Search ~= nil then
		local s = self.State.Search
		local progress = math.clamp((now - s.StartedAt) / math.max(0.1, s.Duration or 3), 0, 1)
		self.SalvageFill.Size = UDim2.fromScale(math.max(0.02, progress), 1)
		self.SalvageLabel.Text = string.format("SEARCHING SALVAGE… %d%%", math.floor(progress * 100))
	end
	self.UpdateAccum += math.clamp(dt, 0, 0.25)
	if self.UpdateAccum >= 0.25 then
		self.UpdateAccum = 0
		if not self.CookingStateReceived and self.CookingStateRetries < 3 and self.Remotes ~= nil and self.Remotes.RequestCookingState ~= nil and now >= (self.CookingStateNextRequestAt or 0) then
			self:_sendCookingStateRequest()
		end
		-- Attribute fallbacks keep HUD correct after respawn/reconnect.
		local skinHunger = self.Player:GetAttribute("Hunger")
		if type(skinHunger) == "number" and skinHunger == skinHunger then
			self.State.Hunger = math.clamp(skinHunger, 0, 100)
		end
		local root = self:_shipRoot()
		if root ~= nil then
			local cargoUsed = tonumber(root:GetAttribute("CargoUsedUnits"))
			if cargoUsed ~= nil then
				self.State.Cargo.UsedUnits = cargoUsed
				self.State.Cargo.MaxUnits = tonumber(root:GetAttribute("CargoMaxUnits")) or self.State.Cargo.MaxUnits
				self.State.Cargo.EstimatedMarks = tonumber(root:GetAttribute("CargoEstimatedMarks")) or self.State.Cargo.EstimatedMarks
			end
			self.State.Anchor = tostring(root:GetAttribute("TT_AnchorState") or self.State.Anchor or "Raised")
			self.State.Monster.Active = root:GetAttribute("TT_MonsterActive") == true
			self.State.Monster.Id = root:GetAttribute("TT_MonsterId") or self.State.Monster.Id
			self.State.Monster.Phase = tostring(root:GetAttribute("TT_MonsterPhase") or self.State.Monster.Phase or "Dormant")
			self.State.Monster.Health = tonumber(root:GetAttribute("TT_MonsterHealth")) or self.State.Monster.Health
			self.State.Monster.MaxHealth = tonumber(root:GetAttribute("TT_MonsterMaxHealth")) or self.State.Monster.MaxHealth
			self.State.Monster.Vulnerable = root:GetAttribute("TT_MonsterVulnerable") == true
			self.State.Monster.AttackSide = root:GetAttribute("TT_MonsterAttackSide")
			local objectiveAttr = root:GetAttribute("TT_MonsterObjective")
			if type(objectiveAttr) == "string" and objectiveAttr ~= "" then
				self.State.Monster.Objective = objectiveAttr
			end
			if root:GetAttribute("TT_MonsterLastOutcome") ~= nil then
				self.State.Monster.Outcome = root:GetAttribute("TT_MonsterLastOutcome")
			end
			self.State.HatchesSecured = root:GetAttribute("TT_HatchesSecured") == true
				or root:GetAttribute("TT_DeckWaterHatchesSecured") == true
			local trap = self.State.Trap
			local trapAttr = root:GetAttribute("TrapState")
			if type(trapAttr) == "string" and trapAttr ~= "" then
				trap.State = trapAttr
			end
			trap.PortChainReady = root:GetAttribute("TrapPortChainReady") == true
			trap.StarboardChainReady = root:GetAttribute("TrapStarboardChainReady") == true
			trap.TensionProgress = tonumber(root:GetAttribute("TrapTensionProgress")) or trap.TensionProgress or 0
			trap.HoldRemaining = tonumber(root:GetAttribute("TrapHoldRemaining")) or trap.HoldRemaining or 0
			trap.LureExpiresAt = tonumber(root:GetAttribute("TrapLureExpiresAt")) or trap.LureExpiresAt or 0
			trap.MonsterId = root:GetAttribute("TrapMonsterId") or trap.MonsterId
			trap.LastFailure = root:GetAttribute("TrapLastFailure") or trap.LastFailure
		end
		self.State.Phase = tostring(Workspace:GetAttribute("TT_VoyagePhase") or self.State.Phase)
		self:_refreshStatus()
		self:_refreshMonsterHud()
		self:_updateReadiness()
		if self.ShipSystemsFrame ~= nil and self.ShipSystemsFrame.Visible then
			self:_refreshShipSystems()
		end
	end
	self.PromptAccum += math.clamp(dt, 0, 0.25)
	if self.PromptAccum >= 0.2 then
		self.PromptAccum = 0
		self:_updateStationPrompt()
		if self.HeldFish ~= nil then
			self.HeldFish:Update()
		end
		self:_updateCookerPrompt()
	end
end

return GameplayOverlay
