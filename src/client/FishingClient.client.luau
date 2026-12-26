--!nonstrict
-- The explicit V1.2 place never starts this legacy gameplay owner.
if game:GetService("Workspace"):GetAttribute("TT_GameplayExperience") == "SubmarineV12" then return end
--[[
FishingClient - TEMPEST TIDE fishing client (LocalScript / StarterPlayerScripts).

  * waits for ReplicatedStorage.FishingShared (FishingConfig, FishCatalog,
    FishingMath, FishingUITheme) + ReplicatedStorage.TempestTide.Remotes
  * resolves rod origin from a ship rail attachment or character hand
  * casts via contextual input (mouse/keyboard, gamepad, touch buttons)
  * floats a bobber on WaterSurfaceSampler.sample() with the shared server
    clock, orientation from the water normal, light velocity drift, rope beam
    with sag/tension, bite dip + splash
  * parchment/wood/brass fight panel: tension lane safe band + needle,
    progress, stamina, timer, REEL/EASE/STEER guidance, species hidden
  * catch card 1.5-2.5s, creel/journal updated only from server payloads,
    clear error toasts, reduced-motion aware, no full-screen cover
]]

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")

local function currentTopInset(): number
	local ok, inset = pcall(function()
		return GuiService:GetGuiInset()
	end)
	if ok and inset ~= nil then
		return math.clamp((inset.Y or 0), 0, 200)
	end
	return 0
end

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- ---------------------------------------------------------------------------
-- Shared modules (guarded)
-- ---------------------------------------------------------------------------
local function safeRequire(folder, name, timeout)
	if folder == nil then
		return nil
	end
	local mod = folder:WaitForChild(name, timeout or 20)
	if mod == nil then
		warn("[FishingClient] missing module: " .. tostring(name))
		return nil
	end
	local ok, res = pcall(require, mod)
	if not ok then
		warn("[FishingClient] require " .. tostring(name) .. " failed: " .. tostring(res))
		return nil
	end
	return res
end

local fishingShared = ReplicatedStorage:WaitForChild("FishingShared", 30)
local FishingConfig = safeRequire(fishingShared, "FishingConfig", 15)
local FishCatalog = safeRequire(fishingShared, "FishCatalog", 15)
local FishingMath = safeRequire(fishingShared, "FishingMath", 15)
local FishingUITheme = safeRequire(fishingShared, "FishingUITheme", 15)
local oceanShared = ReplicatedStorage:WaitForChild("OceanShared", 20)
local WaterSurfaceSampler = safeRequire(oceanShared, "WaterSurfaceSampler", 15)

if FishingConfig == nil or FishingUITheme == nil then
	warn("[FishingClient] FishingShared modules unavailable; fishing client not started")
	return nil
end

local tempestTide = ReplicatedStorage:WaitForChild("TempestTide", 30)
local remotes = tempestTide ~= nil and tempestTide:WaitForChild("Remotes", 20) or nil
if remotes == nil then
	warn("[FishingClient] TempestTide.Remotes missing; fishing client not started")
	return nil
end

local REMOTES = FishingConfig.Remotes or {}
local castRemote = remotes:WaitForChild(REMOTES.CastRequest or "FishingCastRequest", 20)
local hookRemote = remotes:WaitForChild(REMOTES.HookRequest or "FishingHookRequest", 20)
local actionRemote = remotes:WaitForChild(REMOTES.Action or "FishingAction", 20)
local cancelRequestRemote = remotes:WaitForChild("FishingCancelRequest", 20)
local stateRemote = remotes:WaitForChild(REMOTES.State or "FishingState", 20)
local fightUpdateRemote = remotes:WaitForChild(REMOTES.FightUpdate or "FishingFightUpdate", 20)
local catchResultRemote = remotes:WaitForChild(REMOTES.CatchResult or "FishingCatchResult", 20)
local cancelRemote = remotes:WaitForChild(REMOTES.Cancel or "FishingCancel", 20)

-- Client-local intent signal from the helm Ship Systems panel (GameplayOverlay)
-- so solo players can start a cast without walking to the rail. FishingClient
-- remains the single owner of cast origin/target, minigame input and cleanup.
local fishingIntent = remotes:FindFirstChild("FishingIntent")
if fishingIntent ~= nil and not fishingIntent:IsA("BindableEvent") then
	pcall(function()
		fishingIntent:Destroy()
	end)
	fishingIntent = nil
end
if fishingIntent == nil then
	fishingIntent = Instance.new("BindableEvent")
	fishingIntent.Name = "FishingIntent"
	fishingIntent.Parent = remotes
end

local THEME = FishingUITheme
local PAL = THEME.Palette
local Limits = FishingConfig.Limits or {}
local Rods = FishingConfig.Rods or {}
local Zones = FishingConfig.Zones or {}
local FightCfg = FishingConfig.Fight or {}
local ACTIONS = FishingConfig.ActionWhitelist or { Reel = true, Ease = true, Idle = true }

-- ---------------------------------------------------------------------------
-- Constants / helpers
-- ---------------------------------------------------------------------------
local CAST_ANIM_TIME = 0.3
local FIGHT_SEND_INTERVAL = 0.1
local CAST_ORIGIN_MAX = Limits.MaxCastOriginDistance or 14
local MAX_CAST_DISTANCE = Limits.MaxCastDistance or 95
local HOOK_WINDOW = Limits.HookWindow or 0.85

local function clamp(v, lo, hi)
	if v < lo then
		return lo
	elseif v > hi then
		return hi
	end
	return v
end

local function isFiniteNumber(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function isReducedMotion()
	if Workspace:GetAttribute("ReducedMotion") == true then
		return true
	end
	if player:GetAttribute("ReducedMotion") == true then
		return true
	end
	return false
end

local function nowServer()
	local ok, v = pcall(function()
		return Workspace:GetServerTimeNow()
	end)
	if ok and isFiniteNumber(v) then
		return v
	end
	return os.clock()
end

local function new(className, props, parent)
	local inst = Instance.new(className)
	if props ~= nil then
		for k, v in pairs(props) do
			inst[k] = v
		end
	end
	inst.Parent = parent
	return inst
end

local function makeLabel(parent, text, size, pos, textSize, color, alignment)
	local lbl = new("TextLabel", {
		Name = "Label",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = text or "",
		Size = size,
		Position = pos,
		TextSize = textSize or 14,
		TextColor3 = color or PAL.MainInk,
		TextXAlignment = alignment or Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		RichText = false,
		TextWrapped = false,
	}, parent)
	THEME.applyFont(lbl, textSize or 14)
	return lbl
end

local function makeBar(parent, pos, size, fillColor)
	local bg = new("Frame", {
		Name = "Bar",
		BackgroundColor3 = PAL.SecondaryWood,
		BorderSizePixel = 0,
		Position = pos,
		Size = size,
	}, parent)
	new("UICorner", { CornerRadius = UDim.new(0, 4) }, bg)
	local fill = new("Frame", {
		Name = "Fill",
		BackgroundColor3 = fillColor,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 0, 0),
		Size = UDim2.new(0, 0, 1, 0),
	}, bg)
	new("UICorner", { CornerRadius = UDim.new(0, 4) }, fill)
	return bg, fill
end

-- ---------------------------------------------------------------------------
-- Runtime state
-- ---------------------------------------------------------------------------
local session = nil -- active server session mirror
local inventory = nil -- last server-provided inventory summary
local pendingCast = false
local castLockUntil = 0

local held = {
	mouseReel = false,
	keyReel = false,
	keyEase = false,
	gamepadReel = false,
	gamepadEase = false,
	touchReel = false,
	touchEase = false,
}
local touchSteer = 0
local gamepadSteer = 0

local lastSentAction = nil
local lastSentSteer = 0
local lastSentAt = 0
local lastSentSession = nil
local sendAccumulator = 0

-- Forward declarations (called from closures created before their definitions).
local requestCast
local requestHook
local requestCancel
local updateFightReadouts

-- Stay hidden behind the title menu until the voyage starts (race-proof gate
-- matching ShipClient: probe for the menu stack, retry HandoffSignals forever
-- while the title is up, and only skip for a genuine game place).
local MENU_PROBE_SECONDS = 5
local HANDOFF_WAIT_RETRY = 30
local HANDOFF_SOFT_WARN_SECONDS = 300

local function hasMenuStack()
	return ReplicatedFirst:FindFirstChild("Menu") ~= nil or ReplicatedFirst:FindFirstChild("MenuBoot") ~= nil
end

local function waitForMenuHandoff()
	local hasMenu = hasMenuStack()
	if not hasMenu then
		local probeStart = os.clock()
		while not hasMenu and os.clock() - probeStart < MENU_PROBE_SECONDS do
			if Workspace:GetAttribute("StormMenuActive") == true then
				hasMenu = true
				break
			end
			task.wait(0.1)
			hasMenu = hasMenuStack()
		end
	end
	if not hasMenu then
		-- Genuine game place (no ReplicatedFirst menu stack). Still honor an
		-- explicit menu-active guard if one is set.
		while Workspace:GetAttribute("StormMenuActive") == true do
			task.wait(0.1)
		end
		return
	end

	-- Menu stack exists: wait for HandoffSignals with safe retries. Never
	-- proceed on a WaitForChild timeout while the title is up.
	local handoff = ReplicatedFirst:FindFirstChild("HandoffSignals")
	while handoff == nil do
		handoff = ReplicatedFirst:WaitForChild("HandoffSignals", HANDOFF_WAIT_RETRY)
		if handoff == nil then
			task.wait(0.25)
		end
	end

	local startedAt = os.clock()
	local lastWarnAt = 0
	while handoff:GetAttribute("VoyageStarted") ~= true or Workspace:GetAttribute("StormMenuActive") == true do
		local now = os.clock()
		if now - startedAt > HANDOFF_SOFT_WARN_SECONDS and now - lastWarnAt > 60 then
			lastWarnAt = now
			warn("[FishingClient] still waiting for title menu VoyageStarted handoff; fishing UI held")
		end
		task.wait(0.1)
	end
end
waitForMenuHandoff()

-- ---------------------------------------------------------------------------
-- ScreenGui
-- ---------------------------------------------------------------------------
local gui = new("ScreenGui", {
	Name = "FishingGui",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 6,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)

-- Shared HUD layout/priority coordinator (guarded; falls back to PlayerGui attrs).
local coordinator = nil
do
	local okFolder, clientFolder = pcall(function()
		return ReplicatedStorage:WaitForChild("GameplayClient", 5)
	end)
	if okFolder and clientFolder ~= nil then
		local mod = clientFolder:FindFirstChild("GameplayHudCoordinator")
		if mod ~= nil then
			local okReq, res = pcall(require, mod)
			if okReq and type(res) == "table" and type(res.shared) == "function" then
				coordinator = res.shared()
			end
		end
	end
end
local function setCoordinator(name, enabled)
	if coordinator ~= nil then
		pcall(function()
			coordinator:set(name, enabled == true)
		end)
	end
end

-- Idle prompt (small, not a cover) --------------------------------------------
local idleHint = new("Frame", {
	Name = "IdleHint",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 14, 1, -14),
	Size = UDim2.new(0, 240, 0, 34),
	Visible = false,
}, gui)
THEME.styleWoodFrame(idleHint, 8)
local idleHintScale = new("UIScale", { Scale = 1 }, idleHint)
local idleHintLabel = makeLabel(idleHint, "F  CAST", UDim2.new(1, -16, 1, 0), UDim2.new(0, 8, 0, 0), 12, PAL.LightAntiqueGold, Enum.TextXAlignment.Center)
THEME.applyFont(idleHintLabel, 12)
idleHintLabel.TextWrapped = true

local function updateIdleHintEquipment()
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local text = if touch then "TAP TO CAST" else "F  CAST"
	if inventory ~= nil then
		local rodKey = inventory.EquippedRod or "Basic"
		local baitKey = inventory.EquippedBait or "Worm"
		local rodName = (Rods[rodKey] and Rods[rodKey].DisplayName) or tostring(rodKey)
		local baitName = (FishingConfig.Baits and FishingConfig.Baits[baitKey] and FishingConfig.Baits[baitKey].DisplayName) or tostring(baitKey)
		local count = 0
		if type(inventory.Baits) == "table" then
			count = tonumber(inventory.Baits[baitKey]) or 0
		end
		if touch then
			text = string.format("TAP TO CAST  ·  %s", rodName)
		else
			text = string.format("%s  ·  %s  ·  %s x%d", text, rodName, baitName, count)
		end
	end
	idleHintLabel.Text = text
end

-- Fight panel ------------------------------------------------------------------
local panel = new("Frame", {
	Name = "FightPanel",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -108),
	Size = UDim2.new(0, 340, 0, 206),
	Visible = false,
}, gui)
THEME.styleWoodFrame(panel, 10)
local panelScale = new("UIScale", { Scale = 1 }, panel)

local body = new("Frame", {
	Name = "Parchment",
	BackgroundTransparency = 0,
	BorderSizePixel = 0,
	Position = UDim2.new(0, 6, 0, 6),
	Size = UDim2.new(1, -12, 1, -12),
}, panel)
THEME.styleParchmentFrame(body, 8)
local bodyStroke = body:FindFirstChildOfClass("UIStroke")
if bodyStroke ~= nil then
	bodyStroke.Thickness = 1.5
	bodyStroke.Color = PAL.BrassDark
end

local titleLabel = makeLabel(body, "FISHING", UDim2.new(1, -100, 0, 26), UDim2.new(0, 10, 0, 4), 22, PAL.MainInk)
local zoneLabel = makeLabel(body, "", UDim2.new(1, -100, 0, 18), UDim2.new(0, 10, 0, 28), 13, PAL.MutedInk)
local timerLabel = makeLabel(body, "", UDim2.new(0, 88, 0, 26), UDim2.new(1, -98, 0, 4), 20, PAL.AgedGold, Enum.TextXAlignment.Right)
new("Frame", {
	BackgroundColor3 = PAL.AgedGold,
	BackgroundTransparency = 0.45,
	BorderSizePixel = 0,
	Position = UDim2.new(0, 10, 0, 50),
	Size = UDim2.new(1, -20, 0, 1),
}, body)

-- Tension lane
local tensionLabel = makeLabel(body, "TENSION", UDim2.new(0, 120, 0, 16), UDim2.new(0, 10, 0, 54), 12, PAL.MutedInk)
local lane = new("Frame", {
	Name = "TensionLane",
	BackgroundColor3 = PAL.DarkWood,
	BorderSizePixel = 0,
	Position = UDim2.new(0, 10, 0, 71),
	Size = UDim2.new(1, -20, 0, 28),
	ClipsDescendants = true,
}, body)
new("UICorner", { CornerRadius = UDim.new(0, 5) }, lane)
local laneStroke = new("UIStroke", { Color = PAL.Brass, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, lane)
local safeBand = new("Frame", {
	Name = "SafeBand",
	BackgroundColor3 = PAL.SafeGreen,
	BackgroundTransparency = 0.25,
	BorderSizePixel = 0,
	Position = UDim2.new(0.25, 0, 0, 2),
	Size = UDim2.new(0.53, 0, 1, -4),
}, lane)
new("UICorner", { CornerRadius = UDim.new(0, 3) }, safeBand)
local fishMarker = new("Frame", {
	Name = "FishMarker",
	BackgroundColor3 = PAL.WarmAmber,
	BackgroundTransparency = 0.55,
	BorderSizePixel = 0,
	Position = UDim2.new(0.5, -2, 0, 0),
	Size = UDim2.new(0, 4, 1, 0),
	ZIndex = 2,
}, lane)
local needle = new("Frame", {
	Name = "Needle",
	BackgroundColor3 = PAL.LightAntiqueGold,
	BorderSizePixel = 0,
	Position = UDim2.new(0, -2, 0, 0),
	Size = UDim2.new(0, 5, 1, 0),
	ZIndex = 3,
}, lane)

local progressTitle = makeLabel(body, "CATCH PROGRESS", UDim2.new(0, 140, 0, 14), UDim2.new(0, 10, 0, 103), 12, PAL.MutedInk)
local progressValue = makeLabel(body, "0%", UDim2.new(0, 60, 0, 14), UDim2.new(1, -70, 0, 103), 12, PAL.MainInk, Enum.TextXAlignment.Right)
local progressBg, progressFill = makeBar(body, UDim2.new(0, 10, 0, 119), UDim2.new(1, -20, 0, 12), PAL.AgedGold)
local staminaTitle = makeLabel(body, "STAMINA", UDim2.new(0, 140, 0, 14), UDim2.new(0, 10, 0, 136), 12, PAL.MutedInk)
local staminaValue = makeLabel(body, "", UDim2.new(0, 80, 0, 14), UDim2.new(1, -90, 0, 136), 12, PAL.MainInk, Enum.TextXAlignment.Right)
local staminaBg, staminaFill = makeBar(body, UDim2.new(0, 10, 0, 152), UDim2.new(1, -20, 0, 10), PAL.CoolMoonTeal)
local hintsLabel = makeLabel(body, "Hold REEL to gain line  ·  EASE when tension runs hot\nA/D or Left Stick steers toward the fish", UDim2.new(1, -20, 0, 42), UDim2.new(0, 10, 0, 170), 12, PAL.MutedInk)
THEME.applyFont(hintsLabel, 12)
hintsLabel.TextWrapped = true

-- Bite / waiting boxes (overlay the middle of the parchment)
local biteBox = new("Frame", {
	Name = "BiteBox",
	BackgroundTransparency = 1,
	Position = UDim2.new(0, 10, 0, 56),
	Size = UDim2.new(1, -20, 0, 130),
	Visible = false,
}, body)
local biteTitle = makeLabel(biteBox, "BITE!", UDim2.new(1, 0, 0, 44), UDim2.new(0, 0, 0, 8), 34, PAL.DangerRed, Enum.TextXAlignment.Center)
local biteSub = makeLabel(biteBox, "HOOK NOW — F / Click / HOOK", UDim2.new(1, 0, 0, 22), UDim2.new(0, 0, 0, 52), 15, PAL.MainInk, Enum.TextXAlignment.Center)
local biteBarBg, biteBarFill = makeBar(biteBox, UDim2.new(0, 0, 0, 88), UDim2.new(1, 0, 0, 14), PAL.WarmAmber)
local waitingBox = new("Frame", {
	Name = "WaitingBox",
	BackgroundTransparency = 1,
	Position = UDim2.new(0, 10, 0, 56),
	Size = UDim2.new(1, -20, 0, 130),
	Visible = false,
}, body)
local waitingTitle = makeLabel(waitingBox, "Waiting for a bite...", UDim2.new(1, 0, 0, 40), UDim2.new(0, 0, 0, 14), 22, PAL.MainInk, Enum.TextXAlignment.Center)
local waitingSub = makeLabel(waitingBox, "Watch the bobber — hook the instant it dips", UDim2.new(1, 0, 0, 24), UDim2.new(0, 0, 0, 56), 13, PAL.MutedInk, Enum.TextXAlignment.Center)
local castSub = makeLabel(waitingBox, "Casting...", UDim2.new(1, 0, 0, 22), UDim2.new(0, 0, 0, 88), 13, PAL.AgedGold, Enum.TextXAlignment.Center)

-- Toast ------------------------------------------------------------------------
local toast = new("Frame", {
	Name = "Toast",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 86),
	Size = UDim2.new(0, 340, 0, 42),
	Visible = false,
}, gui)
THEME.styleWoodFrame(toast, 8)
local toastScale = new("UIScale", { Scale = 1 }, toast)
local toastLabel = makeLabel(toast, "", UDim2.new(1, -20, 1, 0), UDim2.new(0, 10, 0, 0), 15, PAL.ParchmentHighlight, Enum.TextXAlignment.Center)
toastLabel.TextWrapped = true
local toastToken = 0
local lastEndToastAt = 0

local function showToast(message, kind)
	if type(message) ~= "string" or message == "" then
		return
	end
	toastLabel.Text = string.sub(message, 1, 160)
	if kind == "error" then
		toastLabel.TextColor3 = PAL.DangerRedBright
	elseif kind == "success" then
		toastLabel.TextColor3 = PAL.LightAntiqueGold
	elseif kind == "bite" then
		toastLabel.TextColor3 = PAL.WarmAmber
	else
		toastLabel.TextColor3 = PAL.ParchmentHighlight
	end
	toast.Visible = true
	toastToken += 1
	local token = toastToken
	task.delay(2.8, function()
		if toastToken == token then
			toast.Visible = false
		end
	end)
end

-- Catch card -------------------------------------------------------------------
local catchCard = new("Frame", {
	Name = "CatchCard",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.4, 0),
	Size = UDim2.new(0, 320, 0, 176),
	Visible = false,
}, gui)
THEME.styleWoodFrame(catchCard, 10)
local catchScale = new("UIScale", { Scale = 0.9 }, catchCard)
local catchBody = new("Frame", {
	BackgroundTransparency = 0,
	BorderSizePixel = 0,
	Position = UDim2.new(0, 6, 0, 6),
	Size = UDim2.new(1, -12, 1, -12),
}, catchCard)
THEME.styleParchmentFrame(catchBody, 8)
makeLabel(catchBody, "CATCH!", UDim2.new(1, -20, 0, 26), UDim2.new(0, 10, 0, 8), 18, PAL.AgedGold, Enum.TextXAlignment.Center)
local catchName = makeLabel(catchBody, "", UDim2.new(1, -20, 0, 34), UDim2.new(0, 10, 0, 36), 28, PAL.MainInk, Enum.TextXAlignment.Center)
local catchRarity = makeLabel(catchBody, "", UDim2.new(1, -20, 0, 18), UDim2.new(0, 10, 0, 72), 14, PAL.MutedInk, Enum.TextXAlignment.Center)
local catchStats = makeLabel(catchBody, "", UDim2.new(1, -20, 0, 22), UDim2.new(0, 10, 0, 94), 18, PAL.MainInk, Enum.TextXAlignment.Center)
local catchSub = makeLabel(catchBody, "", UDim2.new(1, -20, 0, 18), UDim2.new(0, 10, 0, 122), 12, PAL.MutedInk, Enum.TextXAlignment.Center)
local catchScaleToken = 0

local function playCatchCard(catch)
	if type(catch) ~= "table" then
		return
	end
	local reduced = isReducedMotion()
	catchName.Text = tostring(catch.DisplayName or catch.Species or "Unknown")
	local rarity = tostring(catch.Rarity or "Common")
	catchRarity.Text = string.upper(rarity)
	catchRarity.TextColor3 = THEME.RarityColors[rarity] or PAL.MutedInk
	local weight = tonumber(catch.Weight) or 0
	catchStats.Text = string.format("%.2f kg  ·  %s", weight, tostring(catch.Quality or "Common"))
	catchSub.Text = string.format("Rod: %s  ·  Bait: %s  ·  Saved to creel", tostring(catch.Rod or "Basic"), tostring(catch.Bait or "Worm"))
	catchScaleToken += 1
	local token = catchScaleToken
	catchCard.Visible = true
	setCoordinator("CatchCard", true)
	if reduced then
		catchScale.Scale = 1
		catchCard.Position = UDim2.new(0.5, 0, 0.4, 0)
	else
		catchScale.Scale = 0.82
		catchCard.Position = UDim2.new(0.5, 0, 0.46, 0)
		TweenService:Create(catchScale, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		TweenService:Create(catchCard, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.new(0.5, 0, 0.4, 0) }):Play()
	end
	local lifetime = 2.2
	task.delay(lifetime, function()
		if catchScaleToken == token then
			catchCard.Visible = false
			setCoordinator("CatchCard", false)
		end
	end)
end

-- Creel / journal --------------------------------------------------------------
local creelButton = new("TextButton", {
	Name = "CreelButton",
	AnchorPoint = Vector2.new(0, 0),
	Position = UDim2.new(0, 218, 0, 12 + currentTopInset()),
	Size = UDim2.new(0, 112, 0, 32),
	Text = "CREEL (0)",
	TextColor3 = PAL.LightAntiqueGold,
	TextSize = 13,
	AutoButtonColor = true,
	BorderSizePixel = 0,
	BackgroundTransparency = 0,
}, gui)
THEME.styleWoodFrame(creelButton, 8)
THEME.applyFont(creelButton, 13)
local creelButtonScale = new("UIScale", { Scale = 1 }, creelButton)

local creelPanel = new("Frame", {
	Name = "CreelPanel",
	AnchorPoint = Vector2.new(0, 0),
	Position = UDim2.new(0, 12, 0, 50),
	Size = UDim2.new(0, 280, 0, 280),
	Visible = false,
}, gui)
THEME.styleWoodFrame(creelPanel, 10)
local creelScale = new("UIScale", { Scale = 1 }, creelPanel)
local creelBody = new("Frame", {
	BackgroundTransparency = 0,
	BorderSizePixel = 0,
	Position = UDim2.new(0, 6, 0, 6),
	Size = UDim2.new(1, -12, 1, -12),
}, creelPanel)
THEME.styleParchmentFrame(creelBody, 8)
makeLabel(creelBody, "CREEL & JOURNAL", UDim2.new(1, -20, 0, 24), UDim2.new(0, 10, 0, 6), 18, PAL.MainInk, Enum.TextXAlignment.Center)
local creelStats = makeLabel(creelBody, "", UDim2.new(1, -20, 0, 16), UDim2.new(0, 10, 0, 30), 12, PAL.MutedInk, Enum.TextXAlignment.Center)
local creelScroll = new("ScrollingFrame", {
	Name = "Catches",
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Position = UDim2.new(0, 8, 0, 50),
	Size = UDim2.new(1, -16, 1, -58),
	CanvasSize = UDim2.new(0, 0, 0, 0),
	ScrollBarThickness = 4,
	ScrollBarImageColor3 = PAL.AgedGold,
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, creelBody)
new("UIListLayout", {
	SortOrder = Enum.SortOrder.LayoutOrder,
	Padding = UDim.new(0, 4),
}, creelScroll)
local creelEmpty = makeLabel(creelScroll, "No catches yet. Cast a line.", UDim2.new(1, -8, 0, 30), UDim2.new(0, 4, 0, 4), 13, PAL.MutedInk)
creelEmpty.TextWrapped = true

local function refreshCreel()
	local inv = inventory
	local catches = inv and type(inv.Catches) == "table" and inv.Catches or {}
	for _, child in ipairs(creelScroll:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local count = #catches
	creelButton.Text = "CREEL (" .. tostring(count) .. ")"
	if inv and type(inv.Stats) == "table" then
		creelStats.Text = string.format("Total %d  ·  %.2f kg", tonumber(inv.Stats.TotalCatches) or count, tonumber(inv.Stats.TotalWeight) or 0)
	else
		creelStats.Text = tostring(count) .. " catches"
	end
	local any = false
	for index = count, 1, -1 do
		local entry = catches[index]
		if type(entry) == "table" then
			any = true
			local row = new("Frame", {
				Name = "Catch_" .. tostring(index),
				BackgroundColor3 = PAL.ParchmentHighlight,
				BackgroundTransparency = 0.35,
				BorderSizePixel = 0,
				Size = UDim2.new(1, -4, 0, 34),
				LayoutOrder = count - index,
			}, creelScroll)
			new("UICorner", { CornerRadius = UDim.new(0, 5) }, row)
			local rarity = tostring(entry.Rarity or "Common")
			new("Frame", {
				BackgroundColor3 = THEME.RarityColors[rarity] or PAL.MutedInk,
				BorderSizePixel = 0,
				Position = UDim2.new(0, 5, 0, 7),
				Size = UDim2.new(0, 4, 0, 20),
			}, row)
			local nameLbl = makeLabel(row, tostring(entry.DisplayName or entry.Species or "Fish"), UDim2.new(1, -114, 0, 18), UDim2.new(0, 14, 0, 2), 14, PAL.MainInk)
			local subLbl = makeLabel(row, tostring(entry.Quality or "Common") .. " · " .. rarity, UDim2.new(1, -114, 0, 14), UDim2.new(0, 14, 0, 18), 11, PAL.MutedInk)
			THEME.applyFont(subLbl, 11)
			local weight = tonumber(entry.Weight) or 0
			makeLabel(row, string.format("%.2f kg", weight), UDim2.new(0, 92, 1, 0), UDim2.new(1, -98, 0, 0), 14, PAL.AgedGold, Enum.TextXAlignment.Right)
		end
	end
	creelEmpty.Visible = not any
end

local function applyInventory(summary)
	if type(summary) ~= "table" then
		return
	end
	local clean = {
		EquippedRod = type(summary.EquippedRod) == "string" and summary.EquippedRod or "Basic",
		EquippedBait = type(summary.EquippedBait) == "string" and summary.EquippedBait or "Worm",
		Baits = type(summary.Baits) == "table" and summary.Baits or {},
		RodsOwned = type(summary.RodsOwned) == "table" and summary.RodsOwned or {},
		Catches = type(summary.Catches) == "table" and summary.Catches or {},
		Best = type(summary.Best) == "table" and summary.Best or {},
		Stats = type(summary.Stats) == "table" and summary.Stats or {},
	}
	inventory = clean
	refreshCreel()
	updateIdleHintEquipment()
end

creelButton.Activated:Connect(function()
	if session ~= nil then
		return
	end
	creelPanel.Visible = not creelPanel.Visible
	setCoordinator("Creel", creelPanel.Visible)
end)

-- ---------------------------------------------------------------------------
-- Touch controls
-- ---------------------------------------------------------------------------
local touchEnabled = UserInputService.TouchEnabled or Workspace:GetAttribute("FishingForceTouch") == true
local touchRoot = new("Frame", {
	Name = "TouchControls",
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -14, 1, -14),
	Size = UDim2.new(0, 236, 0, 164),
	BackgroundTransparency = 1,
	Visible = touchEnabled,
}, gui)

-- Forward declarations: touch controls are defined before the fishable-point
-- predicate in this module.
local isNearFishablePoint: () -> boolean = function()
	return false
end

local function isShipHelmActive(): boolean
	local pg = player:FindFirstChildOfClass("PlayerGui")
	local shipGui = pg and pg:FindFirstChild("ShipHudGui")
	if shipGui ~= nil then
		local active = shipGui:GetAttribute("ShipHudHelmActive")
		if type(active) == "boolean" then
			return active
		end
	end
	return false
end
local touchScale = new("UIScale", { Scale = 1 }, touchRoot)

local function makeTouchButton(name, text, pos, size)
	local btn = new("TextButton", {
		Name = name,
		Position = pos,
		Size = size,
		Text = text,
		TextColor3 = PAL.LightAntiqueGold,
		TextSize = 15,
		AutoButtonColor = true,
		BorderSizePixel = 0,
		BackgroundTransparency = 0,
		Active = true,
	}, touchRoot)
	THEME.styleWoodFrame(btn, 8)
	THEME.applyFont(btn, 15)
	btn.TextScaled = true
	return btn
end

local btnPrimary = makeTouchButton("Primary", "CAST", UDim2.new(0, 0, 0, 56), UDim2.new(0, 100, 0, 56))
local btnReel = makeTouchButton("Reel", "REEL", UDim2.new(0, 108, 0, 0), UDim2.new(0, 62, 0, 52))
local btnEase = makeTouchButton("Ease", "EASE", UDim2.new(0, 108, 0, 56), UDim2.new(0, 62, 0, 52))
local btnCancel = makeTouchButton("Cancel", "X", UDim2.new(0, 174, 0, 56), UDim2.new(0, 62, 0, 52))
local btnLeft = makeTouchButton("SteerLeft", "◀", UDim2.new(0, 0, 0, 0), UDim2.new(0, 48, 0, 44))
local btnRight = makeTouchButton("SteerRight", "▶", UDim2.new(0, 54, 0, 0), UDim2.new(0, 48, 0, 44))

-- primary action / hold -----------------------------------------------
local primaryDown = false
btnPrimary.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		primaryDown = true
		if session == nil then
			requestCast()
		elseif session.state == "BiteWindow" then
			requestHook()
			held.touchReel = true
		elseif session.state == "Fighting" then
			held.touchReel = true
		end
	end
end)
btnPrimary.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		primaryDown = false
		held.touchReel = false
	end
end)
btnReel.InputBegan:Connect(function()
	held.touchReel = true
end)
btnReel.InputEnded:Connect(function()
	held.touchReel = false
end)
btnEase.InputBegan:Connect(function()
	held.touchEase = true
end)
btnEase.InputEnded:Connect(function()
	held.touchEase = false
end)
btnCancel.Activated:Connect(function()
	requestCancel()
end)
btnLeft.InputBegan:Connect(function()
	touchSteer = -1
end)
btnLeft.InputEnded:Connect(function()
	if touchSteer == -1 then
		touchSteer = 0
	end
end)
btnRight.InputBegan:Connect(function()
	touchSteer = 1
end)
btnRight.InputEnded:Connect(function()
	if touchSteer == 1 then
		touchSteer = 0
	end
end)

local function updateTouchControls()
	if not touchEnabled then
		touchRoot.Visible = false
		gui:SetAttribute("FishingTouchControlsVisible", false)
		return
	end
	local state = session and session.state or "Idle"
	local cstate = coordinator ~= nil and coordinator:getState() or {}
	local modalOpen = cstate.ModalOpen == true or cstate.Creel == true or cstate.Chart == true
		or cstate.Debrief == true or cstate.CookingPanel == true or cstate.RefitPanel == true
		or cstate.PingWheel == true or cstate.CatchCard == true
	local near = session ~= nil or isNearFishablePoint()
	local visible = near and not modalOpen and not isShipHelmActive()
	touchRoot.Visible = visible
	gui:SetAttribute("FishingTouchControlsVisible", visible)
	if not visible then
		return
	end
	if state == "Idle" then
		btnPrimary.Text = "CAST"
	elseif state == "BiteWindow" then
		btnPrimary.Text = "HOOK!"
	elseif state == "Fighting" then
		btnPrimary.Text = "REEL"
	else
		btnPrimary.Text = "WAIT"
	end
	local fighting = state == "Fighting"
	local active = session ~= nil and state ~= "Idle"
	btnReel.Visible = fighting
	btnEase.Visible = fighting
	btnLeft.Visible = fighting
	btnRight.Visible = fighting
	btnCancel.Visible = active
end

-- ---------------------------------------------------------------------------
-- World rig: bobber, rod tip, rope beam, splash
-- ---------------------------------------------------------------------------
local rigFolder = new("Folder", { Name = "FishingRig_Client" }, Workspace)

local rodTipPart = new("Part", {
	Name = "RodTip",
	Size = Vector3.new(0.12, 0.12, 0.12),
	Transparency = 1,
	CanCollide = false,
	CanQuery = false,
	CanTouch = false,
	Massless = true,
	Anchored = true,
	CastShadow = false,
	CFrame = CFrame.new(0, -50, 0),
}, rigFolder)
local tipAttach = new("Attachment", { Name = "TipAttach" }, rodTipPart)

local bobber = new("Part", {
	Name = "Bobber",
	Shape = Enum.PartType.Ball,
	Size = Vector3.new(0.46, 0.46, 0.46),
	Color = PAL.DangerRedBright,
	Material = Enum.Material.SmoothPlastic,
	Anchored = true,
	CanCollide = false,
	CanQuery = false,
	CanTouch = false,
	CastShadow = true,
	CFrame = CFrame.new(0, -80, 0),
	Transparency = 1,
}, rigFolder)
local bobberStem = new("Part", {
	Name = "BobberStem",
	Shape = Enum.PartType.Cylinder,
	Size = Vector3.new(0.34, 0.11, 0.11),
	Color = PAL.ParchmentHighlight,
	Material = Enum.Material.SmoothPlastic,
	Anchored = true,
	CanCollide = false,
	CanQuery = false,
	CanTouch = false,
	CastShadow = false,
	CFrame = CFrame.new(0, -80, 0),
	Transparency = 1,
}, rigFolder)
local lineAttach = new("Attachment", { Name = "LineAttach", Position = Vector3.new(0, 0.24, 0) }, bobber)

local splash = new("ParticleEmitter", {
	Name = "BiteSplash",
	Enabled = false,
	Rate = 0,
	Lifetime = NumberRange.new(0.25, 0.5),
	Speed = NumberRange.new(3, 6.5),
	SpreadAngle = Vector2.new(50, 50),
	EmissionDirection = Enum.NormalId.Top,
	Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.34),
		NumberSequenceKeypoint.new(0.5, 0.2),
		NumberSequenceKeypoint.new(1, 0),
	}),
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.7, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	}),
	Color = ColorSequence.new(PAL.ParchmentHighlight),
	Acceleration = Vector3.new(0, -16, 0),
	Texture = "rbxasset://textures/particles/sparkles_main.dds",
	LightEmission = 0,
}, bobber)

local beam = new("Beam", {
	Name = "FishingLine",
	Attachment0 = tipAttach,
	Attachment1 = lineAttach,
	Enabled = false,
	Color = ColorSequence.new(PAL.Rope),
	Width0 = 0.07,
	Width1 = 0.06,
	CurveSize0 = 4,
	CurveSize1 = 0,
	Segments = 20,
	FaceCamera = true,
	LightInfluence = 1,
	LightEmission = 0,
	TextureSpeed = 0,
	ZOffset = 0.02,
}, rigFolder)

local function hideRig()
	beam.Enabled = false
	bobber.Transparency = 1
	bobberStem.Transparency = 1
end

local function getCharacterRoot()
	local char = player.Character
	if char == nil then
		return nil, nil
	end
	return char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart, char
end

local ROD_MOUNT_NAMES = {
	FishingRodOrigin = true,
	FishingRodMount = true,
	RodOrigin = true,
	FishingOrigin = true,
	RodRailPort = true,
	RailRodPort = true,
	ShoreFishingPoint = true,
}

local rodMountCache = {}

-- Collect rail / shore rod origins once per cast or character change instead
-- of recursively searching the ship every rendered frame.
local function refreshRodMountCache()
	local found = {}
	local ship = Workspace:FindFirstChild("ExistingShip")
	if ship ~= nil then
		for _, desc in ipairs(ship:GetDescendants()) do
			if ROD_MOUNT_NAMES[desc.Name] and (desc:IsA("Attachment") or desc:IsA("BasePart")) then
				table.insert(found, desc)
			end
		end
	end
	for name in pairs(ROD_MOUNT_NAMES) do
		local direct = Workspace:FindFirstChild(name)
		if direct ~= nil and (direct:IsA("Attachment") or direct:IsA("BasePart")) then
			table.insert(found, direct)
		end
	end
	rodMountCache = found
end

local function resolveRodOrigin()
	local root, char = getCharacterRoot()
	local rootPos = root and root.Position or Vector3.new(0, 0, 0)

	-- 1. Ship rail / shore attachment near this character (<= 12 studs so the
	--    server's rod-origin check against the character root always passes).
	for _, inst in ipairs(rodMountCache) do
		if inst.Parent ~= nil then
			local pos = nil
			if inst:IsA("Attachment") then
				pos = inst.WorldPosition
			elseif inst:IsA("BasePart") then
				pos = inst.Position
			end
			if pos ~= nil and (root == nil or (pos - rootPos).Magnitude <= math.min(CAST_ORIGIN_MAX - 2, 12)) then
				return pos, inst
			end
		end
	end

	-- 2. Character hand (R15 RightHand / R6 Right Arm) or shoulder fallback.
	if char ~= nil then
		local hand = char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm") or char:FindFirstChild("RightHandR15")
		if hand ~= nil and hand:IsA("BasePart") then
			return hand.Position, hand
		end
		local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
		if torso ~= nil and torso:IsA("BasePart") then
			return torso.Position + Vector3.new(0.9, 0.6, 0), torso
		end
	end
	if root ~= nil then
		return root.Position + Vector3.new(0, 1.4, 0), root
	end
	return Vector3.new(0, 10, 0), nil
end

local function getRodTipPosition()
	local origin = resolveRodOrigin()
	local cam = Workspace.CurrentCamera
	local look = cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1)
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.01 then
		flat = Vector3.new(0, 0, -1)
	end
	return origin + flat.Unit * 1.8 + Vector3.new(0, 0.55, 0)
end

local function getWaterMeanLevel()
	if WaterSurfaceSampler ~= nil and type(WaterSurfaceSampler.getMeanWaterLevel) == "function" then
		local ok, v = pcall(function()
			return WaterSurfaceSampler.getMeanWaterLevel()
		end)
		if ok and isFiniteNumber(v) then
			return v
		end
	end
	return 0
end

local function computeCastTarget(origin, maxCast)
	local cam = Workspace.CurrentCamera
	local look = cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1)
	local camPos = cam and cam.CFrame.Position or (origin + Vector3.new(0, 8, 0))
	local waterY = getWaterMeanLevel()
	local target = nil
	if look.Y < -0.03 then
		local t = (waterY - camPos.Y) / look.Y
		if t > 2 and t < 240 then
			target = camPos + look * t
		end
	end
	if target == nil then
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude < 0.01 then
			flat = Vector3.new(0, 0, -1)
		end
		target = Vector3.new(origin.X, waterY, origin.Z) + flat.Unit * math.min(maxCast * 0.6, 40)
	end
	-- Aim at the mean water level and clamp from the rod origin.
	target = Vector3.new(target.X, waterY, target.Z)
	local delta = target - origin
	local dist = delta.Magnitude
	if dist < 0.01 then
		delta = Vector3.new(0, waterY - origin.Y, -10)
		dist = delta.Magnitude
	end
	local desired = clamp(dist, 6, maxCast * 0.94)
	target = origin + delta.Unit * desired
	target = Vector3.new(target.X, waterY + 0.2, target.Z)
	-- Final safety clamp on 3D distance from origin.
	local delta2 = target - origin
	if delta2.Magnitude > maxCast * 0.98 then
		target = origin + delta2.Unit * (maxCast * 0.98)
		target = Vector3.new(target.X, waterY + 0.2, target.Z)
	end
	return target
end

-- ---------------------------------------------------------------------------
-- Session cleanup + state transitions
-- ---------------------------------------------------------------------------
isNearFishablePoint = function(): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return false
	end
	local pos = root.Position
	for _, inst in ipairs(CollectionService:GetTagged("TT_Station")) do
		if inst:IsA("BasePart") and inst:IsDescendantOf(Workspace) then
			local stType = inst:GetAttribute("StationType")
			local stId = inst:GetAttribute("StationId")
			if stType == "Fishing" or stId == "FishingRail" then
				local maxUse = tonumber(inst:GetAttribute("MaxUseDistance")) or 14
				if (pos - inst.Position).Magnitude <= math.min(maxUse, 14) then
					return true
				end
			end
		end
	end
	-- Shore fishing near the launch island (compact map fallback).
	local islandCenter = Vector3.new(30, 0, -26)
	local flatDist = Vector3.new(pos.X - islandCenter.X, 0, pos.Z - islandCenter.Z).Magnitude
	return flatDist <= 32
end

local function refreshIdleHintVisibility()
	local state = coordinator ~= nil and coordinator:getState() or {}
	local phase = Workspace:GetAttribute("TT_VoyagePhase")
	local inVoyage = Workspace:GetAttribute("ShipIntroState") == "NormalSailing"
		or phase == "ActiveVoyage" or phase == "MonsterEncounter" or phase == "ReturningToTunnel"
	local menuActive = Workspace:GetAttribute("StormMenuActive") == true
	local visible = session == nil
		and inVoyage
		and not menuActive
		and isNearFishablePoint()
		and not isShipHelmActive()
		and state.HideIdleHint ~= true
		and state.ModalOpen ~= true
	idleHint.Visible = visible
	gui:SetAttribute("FishingIdleHintVisible", visible)
	updateTouchControls()
	if coordinator ~= nil then
		-- Avoid recursive state churn: only update our own hint priority if changed.
		local current = coordinator:get("IdleFishingHint")
		if current ~= visible then
			pcall(function()
				coordinator:set("IdleFishingHint", visible)
			end)
		end
	end
end

if coordinator ~= nil then
	pcall(function()
		coordinator:subscribe(function(_state)
			pcall(refreshIdleHintVisibility)
		end)
	end)
end

local function refreshGuiState()
	local st = session and session.state or "Idle"
	gui:SetAttribute("FishingState", st)
	gui:SetAttribute("FishingSessionId", session and session.sessionId or "")
	gui:SetAttribute("FishingPanelVisible", panel.Visible)
	gui:SetAttribute("FishingInventoryCount", inventory and type(inventory.Catches) == "table" and #inventory.Catches or 0)
	setCoordinator("FishingMinigame", panel.Visible and session ~= nil and st ~= "Caught")
	updateIdleHintEquipment()
	if session == nil then
		panel.Visible = false
		setCoordinator("FishingMinigame", false)
		hideRig()
	end
	refreshIdleHintVisibility()
	updateTouchControls()
end

local function cleanupSession()
	session = nil
	pendingCast = false
	panel.Visible = false
	biteBox.Visible = false
	waitingBox.Visible = false
	hideRig()
	lastSentAction = nil
	lastSentSteer = 0
	lastSentSession = nil
	setCoordinator("FishingMinigame", false)
	refreshGuiState()
end

-- ---------------------------------------------------------------------------
-- UI mode + readouts
-- ---------------------------------------------------------------------------
local function setPanelStaticElementsVisible(show)
	tensionLabel.Visible = show
	lane.Visible = show
	progressTitle.Visible = show
	progressValue.Visible = show
	progressBg.Visible = show
	staminaTitle.Visible = show
	staminaValue.Visible = show
	staminaBg.Visible = show
	hintsLabel.Visible = show
end

local function zoneLabelText()
	if session == nil then
		return ""
	end
	local z = session.zone and Zones[session.zone]
	local zname = z and z.DisplayName or tostring(session.zone or "Water")
	if isFiniteNumber(session.depth) then
		return string.format("%s  ·  %d m", zname, math.floor(session.depth + 0.5))
	end
	return zname
end

	local function applySafeBand(minRatio, maxRatio)
		local lo = clamp(isFiniteNumber(minRatio) and minRatio or FightCfg.SafeBandMin or 0.25, 0, 1)
		local hi = clamp(isFiniteNumber(maxRatio) and maxRatio or FightCfg.SafeBandMax or 0.78, lo, 1)
		safeBand.Position = UDim2.new(lo, 0, 0, 2)
		safeBand.Size = UDim2.new(math.max(0.01, hi - lo), 0, 1, -4)
	end

local function refreshPanelMode()
	if session == nil then
		panel.Visible = false
		setCoordinator("FishingMinigame", false)
		refreshGuiState()
		return
	end
	panel.Visible = true
	setCoordinator("FishingMinigame", true)
	local st = session.state
	titleLabel.Text = if st == "Fighting" then "FISH ON!" elseif st == "BiteWindow" then "BITE!" elseif st == "Casting" then "CASTING" elseif st == "Waiting" then "WAITING" elseif st == "Caught" then "CAUGHT!" else "FISHING"
	zoneLabel.Text = zoneLabelText()
	timerLabel.Text = ""

	local showFight = st == "Fighting"
	setPanelStaticElementsVisible(showFight)
	biteBox.Visible = st == "BiteWindow"
	waitingBox.Visible = st == "Casting" or st == "Waiting"
	waitingTitle.Text = if st == "Waiting" then "Waiting for a bite..." else "Casting..."
	castSub.Text = if st == "Casting" then "Casting line out..." else ""
	if showFight then
		applySafeBand(session.safeBandMin, session.safeBandMax)
		timerLabel.Text = "0:00"
		updateFightReadouts(session.fight or {})
	end
	refreshGuiState()
end

updateFightReadouts = function(f)
	if type(f) ~= "table" then
		return
	end
	local maxT = tonumber(f.MaxTension) or 100
	local tension = clamp(tonumber(f.Tension) or 0, 0, maxT)
	local ratio = if maxT > 0 then tension / maxT else 0
	needle.Position = UDim2.new(clamp(ratio, 0, 1), -2, 0, 0)
	local bandMin = session and session.safeBandMin or FightCfg.SafeBandMin or 0.25
	local bandMax = session and session.safeBandMax or FightCfg.SafeBandMax or 0.78
	local tstate = THEME.tensionState(ratio, bandMin, bandMax)
	if tstate == "Danger" then
		needle.BackgroundColor3 = THEME.TensionColors.Danger
	elseif tstate == "Pressure" then
		needle.BackgroundColor3 = THEME.TensionColors.Pressure
	else
		needle.BackgroundColor3 = THEME.TensionColors.Needle
	end

	local progress = clamp(tonumber(f.Progress) or 0, 0, 1)
	progressFill.Size = UDim2.new(progress, 0, 1, 0)
	progressValue.Text = string.format("%d%%", math.floor(progress * 100 + 0.5))

	local maxS = tonumber(f.MaxStamina) or 0
	local stamina = clamp(tonumber(f.Stamina) or 0, 0, maxS)
	local staminaRatio = if maxS > 0 then stamina / maxS else 0
	staminaFill.Size = UDim2.new(staminaRatio, 0, 1, 0)
	if f.Exhausted == true then
		staminaValue.Text = "EXHAUSTED"
		staminaValue.TextColor3 = PAL.WarmAmber
	else
		staminaValue.Text = string.format("%d%%", math.floor(staminaRatio * 100 + 0.5))
		staminaValue.TextColor3 = PAL.MainInk
	end
	staminaFill.BackgroundColor3 = if f.Exhausted == true then PAL.WarmAmber else PAL.CoolMoonTeal

	local fishDir = clamp(tonumber(f.FishDirection) or 0, -1, 1)
	fishMarker.Position = UDim2.new(clamp((fishDir + 1) * 0.5, 0, 1), -2, 0, 0)
	fishMarker.BackgroundColor3 = if f.Surge == true then PAL.DangerRedBright else PAL.WarmAmber

	local timeLeft = tonumber(f.TimeLeft) or 0
	if timeLeft < 0 then
		timeLeft = 0
	end
	local mins = math.floor(timeLeft / 60)
	local secs = math.floor(timeLeft % 60)
	timerLabel.Text = string.format("%d:%02d", mins, secs)
	timerLabel.TextColor3 = if timeLeft <= 5 then PAL.DangerRed else PAL.AgedGold
end

-- ---------------------------------------------------------------------------
-- Cast / hook / action / cancel requests
-- ---------------------------------------------------------------------------
requestCast = function()
	if session ~= nil or pendingCast then
		return
	end
	refreshRodMountCache()
	local now = os.clock()
	if now < castLockUntil then
		return
	end
	castLockUntil = now + 0.5
	pendingCast = true
	local origin = resolveRodOrigin()
	local rodKey = inventory and inventory.EquippedRod or "Basic"
	local rod = Rods[rodKey] or Rods.Basic
	local rodMax = math.min(tonumber(rod and rod.MaxCast) or MAX_CAST_DISTANCE, MAX_CAST_DISTANCE)
	local target = computeCastTarget(origin, rodMax)
	castRemote:FireServer({
		RodOrigin = origin,
		Target = target,
	})
	task.delay(1.2, function()
		if pendingCast and session == nil then
			pendingCast = false
		end
	end)
end

requestHook = function()
	if session == nil or session.state ~= "BiteWindow" then
		return
	end
	hookRemote:FireServer({ SessionId = session.sessionId })
end

requestCancel = function()
	if session == nil then
		return
	end
	cancelRequestRemote:FireServer({ SessionId = session.sessionId })
end

-- ---------------------------------------------------------------------------
-- Input (keyboard + mouse + gamepad)
-- ---------------------------------------------------------------------------
local function beginPrimary()
	if session == nil then
		requestCast()
	elseif session.state == "BiteWindow" then
		requestHook()
	end
end

if fishingIntent ~= nil then
	fishingIntent.Event:Connect(function(intent)
		if intent == "Cast" then
			if session == nil then
				requestCast()
			elseif session.state == "BiteWindow" then
				requestHook()
			else
				beginPrimary()
			end
		end
	end)
end

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	local t = input.UserInputType
	if t == Enum.UserInputType.Keyboard then
		local key = input.KeyCode
		if key == Enum.KeyCode.F then
			beginPrimary()
			if session ~= nil and (session.state == "Fighting" or session.state == "BiteWindow") then
				held.keyReel = true
			end
		elseif key == Enum.KeyCode.X then
			held.keyEase = true
		elseif key == Enum.KeyCode.C or key == Enum.KeyCode.Escape then
			requestCancel()
		end
	elseif t == Enum.UserInputType.MouseButton1 then
		beginPrimary()
		if session ~= nil and (session.state == "Fighting" or session.state == "BiteWindow") then
			held.mouseReel = true
		end
	elseif t == Enum.UserInputType.Gamepad1 then
		local key = input.KeyCode
		if key == Enum.KeyCode.ButtonX or key == Enum.KeyCode.ButtonA then
			beginPrimary()
			if session ~= nil and (session.state == "Fighting" or session.state == "BiteWindow") then
				held.gamepadReel = true
			end
		elseif key == Enum.KeyCode.ButtonR2 then
			held.gamepadReel = true
		elseif key == Enum.KeyCode.ButtonL2 then
			held.gamepadEase = true
		elseif key == Enum.KeyCode.ButtonB then
			requestCancel()
		end
	end
end)

UserInputService.InputEnded:Connect(function(input)
	local t = input.UserInputType
	if t == Enum.UserInputType.Keyboard then
		if input.KeyCode == Enum.KeyCode.F then
			held.keyReel = false
		elseif input.KeyCode == Enum.KeyCode.X then
			held.keyEase = false
		end
	elseif t == Enum.UserInputType.MouseButton1 then
		held.mouseReel = false
	elseif t == Enum.UserInputType.Gamepad1 then
		if input.KeyCode == Enum.KeyCode.ButtonR2 or input.KeyCode == Enum.KeyCode.ButtonX or input.KeyCode == Enum.KeyCode.ButtonA then
			held.gamepadReel = false
		elseif input.KeyCode == Enum.KeyCode.ButtonL2 then
			held.gamepadEase = false
		end
	end
end)

UserInputService.InputChanged:Connect(function(input, gameProcessed)
	if input.KeyCode == Enum.KeyCode.Thumbstick1 then
		local x = input.Position.X
		if math.abs(x) < 0.15 then
			gamepadSteer = 0
		else
			gamepadSteer = clamp(x * 1.25, -1, 1)
		end
	end
end)

-- ---------------------------------------------------------------------------
-- Remote handlers
-- ---------------------------------------------------------------------------
local function asSessionId(v)
	if FishingMath ~= nil and type(FishingMath.isValidSessionId) == "function" then
		if FishingMath.isValidSessionId(v) then
			return v
		end
		return nil
	end
	if type(v) == "string" and #v > 0 and #v <= (Limits.MaxSessionIdLength or 64) then
		return v
	end
	return nil
end

local function updateSessionBasics(payload)
	if session == nil then
		return
	end
	if payload.RodOrigin ~= nil and typeof(payload.RodOrigin) == "Vector3" then
		session.rodOrigin = payload.RodOrigin
	end
	if payload.Target ~= nil and typeof(payload.Target) == "Vector3" then
		session.target = payload.Target
	end
	if payload.Zone ~= nil then
		session.zone = payload.Zone
	end
	if isFiniteNumber(payload.Depth) then
		session.depth = payload.Depth
	end
	if payload.RodKey ~= nil then
		session.rodKey = payload.RodKey
	end
	if payload.BaitKey ~= nil then
		session.baitKey = payload.BaitKey
	end
end

stateRemote.OnClientEvent:Connect(function(payload)
	if type(payload) ~= "table" then
		return
	end
	if type(payload.Inventory) == "table" then
		applyInventory(payload.Inventory)
	end
	local st = payload.State
	if type(st) ~= "string" then
		return
	end
	if type(payload.Reason) == "string" and payload.Reason ~= "" then
		if payload.Rejected == true then
			showToast(payload.Reason, "error")
		elseif st ~= "Idle" then
			showToast(payload.Reason, "info")
		elseif os.clock() - lastEndToastAt > 0.6 then
			showToast(payload.Reason, "info")
		end
	end
	if st == "Idle" then
		cleanupSession()
		return
	end
	local sid = asSessionId(payload.SessionId)
	if sid == nil then
		return
	end
	if st == "Casting" then
		if session ~= nil and session.sessionId ~= sid then
			cleanupSession()
		end
		if session == nil then
			session = {
				sessionId = sid,
				state = "Casting",
				castAt = isFiniteNumber(payload.CastAt) and payload.CastAt or (tonumber(payload.ServerTime) or nowServer()),
				drift = Vector3.new(0, 0, 0),
				fight = nil,
				safeBandMin = FightCfg.SafeBandMin or 0.25,
				safeBandMax = FightCfg.SafeBandMax or 0.78,
			}
		end
		session.state = "Casting"
		session.castAt = isFiniteNumber(payload.CastAt) and payload.CastAt or nowServer()
		updateSessionBasics(payload)
		pendingCast = false
		refreshPanelMode()
		return
	end
	if session == nil or session.sessionId ~= sid then
		return
	end
	if st == "Waiting" then
		session.state = "Waiting"
		updateSessionBasics(payload)
		session.biteEnd = nil
		pendingCast = false
		refreshPanelMode()
	elseif st == "BiteWindow" then
		session.state = "BiteWindow"
		updateSessionBasics(payload)
		local now = tonumber(payload.ServerTime) or nowServer()
		local biteAt = isFiniteNumber(payload.BiteAt) and payload.BiteAt or now
		local window = isFiniteNumber(payload.Window) and payload.Window or HOOK_WINDOW
		session.biteStart = biteAt
		session.biteEnd = biteAt + window
		if not isReducedMotion() and bobber.Transparency < 1 then
			pcall(function()
				splash:Emit(16)
			end)
		end
		showToast("Bite! Hook now!", "bite")
		refreshPanelMode()
	elseif st == "Fighting" then
		session.state = "Fighting"
		updateSessionBasics(payload)
		session.fight = type(payload.Fight) == "table" and payload.Fight or {}
		session.safeBandMin = isFiniteNumber(payload.SafeBandMin) and payload.SafeBandMin or FightCfg.SafeBandMin or 0.25
		session.safeBandMax = isFiniteNumber(payload.SafeBandMax) and payload.SafeBandMax or FightCfg.SafeBandMax or 0.78
		session.perfectHook = payload.PerfectHook == true
		if session.perfectHook then
			showToast("Perfect hook! Advantage gained", "success")
		end
		pendingCast = false
		refreshPanelMode()
	elseif st == "Caught" then
		session.state = "Caught"
		refreshGuiState()
	end
end)

fightUpdateRemote.OnClientEvent:Connect(function(payload)
	if type(payload) ~= "table" or session == nil or session.state ~= "Fighting" then
		return
	end
	if payload.SessionId ~= session.sessionId then
		return
	end
	session.fight = payload
	if isFiniteNumber(payload.SafeBandMin) then
		session.safeBandMin = payload.SafeBandMin
	end
	if isFiniteNumber(payload.SafeBandMax) then
		session.safeBandMax = payload.SafeBandMax
	end
	if panel.Visible then
		applySafeBand(session.safeBandMin, session.safeBandMax)
		updateFightReadouts(payload)
	end
end)

catchResultRemote.OnClientEvent:Connect(function(payload)
	if type(payload) ~= "table" then
		return
	end
	if type(payload.Inventory) == "table" then
		applyInventory(payload.Inventory)
	end
	if payload.Success == true and type(payload.Catch) == "table" then
		local catch = payload.Catch
		playCatchCard(catch)
		local weight = tonumber(catch.Weight) or 0
		showToast(string.format("Caught %s — %.2f kg (%s)", tostring(catch.DisplayName or catch.Species or "fish"), weight, tostring(catch.Quality or "Common")), "success")
		if session ~= nil and payload.SessionId == session.sessionId then
			session.state = "Caught"
		end
	else
		local reason = type(payload.Reason) == "string" and payload.Reason or "The fish got away"
		lastEndToastAt = os.clock()
		showToast(reason, "error")
		cleanupSession()
	end
end)

cancelRemote.OnClientEvent:Connect(function(payload)
	if type(payload) ~= "table" then
		return
	end
	if session ~= nil and payload.SessionId ~= nil and payload.SessionId ~= session.sessionId then
		return
	end
	local reason = type(payload.Reason) == "string" and payload.Reason or "Fishing cancelled"
	lastEndToastAt = os.clock()
	if reason ~= "Cancelled" then
		showToast(reason, "info")
	else
		showToast("Fishing cancelled", "info")
	end
	cleanupSession()
end)

-- ---------------------------------------------------------------------------
-- Bobber / rope render step
-- ---------------------------------------------------------------------------
local function safeSample(pos, now)
	if WaterSurfaceSampler == nil or type(WaterSurfaceSampler.sample) ~= "function" then
		return nil
	end
	local ok, sample = pcall(function()
		return WaterSurfaceSampler.sample(pos, now)
	end)
	if ok and type(sample) == "table" then
		return sample
	end
	return nil
end

local function updateWorld(dt)
	if session == nil or session.target == nil then
		hideRig()
		return
	end
	local now = nowServer()
	local tipPos = getRodTipPosition()
	rodTipPart.CFrame = CFrame.new(tipPos)

	local target = session.target
	local st = session.state
	bobber.Transparency = 0
	bobberStem.Transparency = 0
	beam.Enabled = true

	local bobberPos
	local bobberCF
	local sag = 4.2

	if st == "Casting" then
		local alpha = clamp((now - (session.castAt or now)) / CAST_ANIM_TIME, 0, 1)
		local eased = 1 - (1 - alpha) * (1 - alpha)
		local arc = if isReducedMotion() then 0 else math.sin(alpha * math.pi) * 2.6
		bobberPos = tipPos:Lerp(target, eased) + Vector3.new(0, arc, 0)
		bobberCF = CFrame.new(bobberPos)
		sag = 1.0
	else
		local drift = session.drift or Vector3.new(0, 0, 0)
		local driftPos = Vector3.new(target.X + drift.X, target.Y, target.Z + drift.Z)
		local sample = safeSample(driftPos, now)
		local height = sample and tonumber(sample.Height) or target.Y
		local normal = sample and sample.Normal or Vector3.yAxis
		if typeof(normal) ~= "Vector3" or normal.Magnitude < 0.01 then
			normal = Vector3.yAxis
		else
			normal = normal.Unit
		end
		local vel = sample and sample.Velocity or Vector3.zero
		if typeof(vel) ~= "Vector3" then
			vel = Vector3.zero
		end
		-- Gentle drift with the water velocity, clamped and softly pulled back.
		drift += Vector3.new(vel.X, 0, vel.Z) * dt * 0.35
		local mag = drift.Magnitude
		if mag > 3.2 then
			drift = drift * (3.2 / mag)
		end
		drift *= math.exp(-dt * 0.18)
		session.drift = drift

		local y = height + 0.14
		local swayX = 0
		local swayZ = 0
		if st == "BiteWindow" then
			-- Bite dip (skipped for reduced motion).
			if not isReducedMotion() then
				y += -0.26 * (0.6 + 0.4 * math.sin(now * 20))
				swayZ = 0.1 * math.sin(now * 16)
			else
				y += -0.12
			end
		elseif st == "Fighting" then
			local fight = session.fight or {}
			local dir = clamp(tonumber(fight.FishDirection) or 0, -1, 1)
			local maxT = tonumber(fight.MaxTension) or 100
			local tensionRatio = clamp((tonumber(fight.Tension) or 0) / math.max(1, maxT), 0, 1)
			if not isReducedMotion() then
				local wiggle = math.sin(now * 6) * 0.55
				swayX = dir * 0.9 + wiggle * 0.35
				swayZ = wiggle * 0.25
				y += -0.06 - 0.05 * math.sin(now * 9)
			end
			sag = 4.4 - 3.6 * clamp(tensionRatio * 1.25, 0, 1)
		else
			-- Waiting: tiny bob with the swell only (already in height), tiny sag breathe.
			if not isReducedMotion() then
				sag = 4.2 + 0.35 * math.sin(now * 1.6)
			end
		end

		bobberPos = Vector3.new(driftPos.X + swayX, y, driftPos.Z + swayZ)
		-- Orientation from the water normal (up = normal, right-handed frame).
		local up = normal
		local right = up:Cross(Vector3.new(0, 0, 1))
		if right.Magnitude < 0.001 then
			right = Vector3.new(1, 0, 0)
		else
			right = right.Unit
		end
		local back = right:Cross(up)
		if back.Magnitude < 0.001 then
			back = Vector3.new(0, 0, 1)
		else
			back = back.Unit
		end
		bobberCF = CFrame.fromMatrix(bobberPos, right, up, back)
	end

	bobber.CFrame = bobberCF
	bobberStem.CFrame = bobberCF * CFrame.new(0, 0.27, 0) * CFrame.Angles(0, 0, math.rad(90))
	beam.CurveSize0 = sag
	beam.CurveSize1 = 0
end

-- ---------------------------------------------------------------------------
-- Fight action sender (<= 10 Hz, on change or every 0.4s keepalive)
-- ---------------------------------------------------------------------------
local function computeSteer()
	local keyboard = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then
		keyboard += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then
		keyboard -= 1
	end
	local steer = 0
	if math.abs(keyboard) > 0 then
		steer = keyboard
	end
	if math.abs(touchSteer) > math.abs(steer) then
		steer = touchSteer
	end
	if math.abs(gamepadSteer) > math.abs(steer) then
		steer = gamepadSteer
	end
	return clamp(steer, -1, 1)
end

local function computeAction()
	local reelHeld = held.mouseReel or held.keyReel or held.gamepadReel or held.touchReel
	local easeHeld = held.keyEase or held.gamepadEase or held.touchEase
	local action = "Idle"
	if reelHeld then
		action = "Reel"
	elseif easeHeld then
		action = "Ease"
	end
	if not ACTIONS[action] then
		action = "Idle"
	end
	return action
end

local function sendFightAction(dt)
	if session == nil or session.state ~= "Fighting" then
		sendAccumulator = 0
		return
	end
	sendAccumulator += dt
	if sendAccumulator < FIGHT_SEND_INTERVAL then
		return
	end
	sendAccumulator = 0
	local action = computeAction()
	local steer = computeSteer()
	local now = os.clock()
	local sessionChanged = lastSentSession ~= session.sessionId
	local changed = sessionChanged or action ~= lastSentAction or math.abs(steer - lastSentSteer) > 0.001
	local keepalive = now - lastSentAt >= 0.4
	if not (changed or keepalive) then
		return
	end
	if not ACTIONS[action] then
		action = "Idle"
	end
	steer = clamp(steer, -1, 1)
	lastSentAction = action
	lastSentSteer = steer
	lastSentAt = now
	lastSentSession = session.sessionId
	actionRemote:FireServer({
		SessionId = session.sessionId,
		Action = action,
		Steer = steer,
	})
end

-- ---------------------------------------------------------------------------
-- Render loop + UI refresh
-- ---------------------------------------------------------------------------
local function updateScale()
	local viewport = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
	local portrait = viewport.Y > viewport.X * 1.15
	local compact = viewport.X < 820 or viewport.Y < 500 or portrait
	local narrow = viewport.X < 620
	local s = clamp((viewport.X - 24) / 380, 0.62, 1)
	panelScale.Scale = clamp(s, 0.82, 1)
	catchScale.Scale = 1
	idleHintScale.Scale = clamp(s, 0.78, 1)
	touchScale.Scale = clamp(s, 0.72, 1)
	creelButtonScale.Scale = clamp(s, 0.78, 1)
	creelScale.Scale = clamp(s, 0.78, 1)
	toastScale.Scale = clamp(s, 0.78, 1)
	toast.Size = UDim2.new(0, math.min(340, math.max(220, viewport.X - 24)), 0, 42)
	-- Keep the fishing toast clear of the top status strip and the CHART /
	-- CREW PING buttons on narrow portrait/tablet layouts.
	if portrait then
		toast.Position = UDim2.new(0.5, 0, 0, 142)
		toastScale.Scale = clamp((viewport.X - 24) / 420, 0.74, 1)
	elseif viewport.X < 950 then
		toast.Position = UDim2.new(0.5, 0, 0, 86)
		toastScale.Scale = clamp((viewport.X - 500) / 420, 0.68, 1)
	else
		toast.Position = UDim2.new(0.5, 0, 0, 86)
		toastScale.Scale = clamp((viewport.X - 24) / 420, 0.74, 1)
	end
	-- Responsive positions/sizes: fight panel sits above the compact ship HUD.
	if compact then
		panel.Size = UDim2.new(0, math.min(320, math.max(268, viewport.X - 40)), 0, 196)
		panel.Position = if touchEnabled and (portrait or narrow)
			then UDim2.new(0.5, 0, 1, -190)
			else UDim2.new(0.5, 0, 1, -78)
		catchCard.Size = UDim2.new(0, math.min(300, math.max(260, viewport.X - 44)), 0, 164)
		creelButton.Position = UDim2.new(0, 218, 0, 12 + currentTopInset())
		-- On narrow portrait, clear the top-right status strip and CHART/CREW
		-- buttons (y 12..134) so the journal never covers them.
		creelPanel.Position = if narrow then UDim2.new(0, 10, 0, 142) else UDim2.new(0, 10, 0, 46)
		creelPanel.Size = UDim2.new(0, math.min(280, math.max(230, viewport.X - 28)), 0, math.min(280, math.max(200, viewport.Y - 160)))
		idleHint.Position = if touchEnabled and (portrait or narrow)
			then UDim2.new(0, 10, 1, -184)
			else UDim2.new(0, 10, 1, -70)
		idleHint.Size = UDim2.new(0, math.min(230, math.max(190, viewport.X - 28)), 0, 32)
	else
		panel.Size = UDim2.new(0, 340, 0, 206)
		panel.Position = UDim2.new(0.5, 0, 1, -108)
		catchCard.Size = UDim2.new(0, 320, 0, 176)
		creelButton.Position = UDim2.new(0, 218, 0, 12 + currentTopInset())
		creelPanel.Position = UDim2.new(0, 12, 0, 50)
		creelPanel.Size = UDim2.new(0, 280, 0, 280)
		idleHint.Position = UDim2.new(0, 14, 1, -14)
		idleHint.Size = UDim2.new(0, 240, 0, 34)
	end
end

local function updateBiteBar()
	if session == nil or session.state ~= "BiteWindow" then
		return
	end
	local now = nowServer()
	local startT = session.biteStart or now
	local endT = session.biteEnd or (startT + HOOK_WINDOW)
	local span = math.max(0.01, endT - startT)
	local remaining = clamp((endT - now) / span, 0, 1)
	biteBarFill.Size = UDim2.new(remaining, 0, 1, 0)
	biteBarFill.BackgroundColor3 = if remaining < 0.3 then PAL.DangerRedBright else PAL.WarmAmber
end

local lastFrameClock = os.clock()
local hintRefreshAccum = 0
local renderConnection = RunService.RenderStepped:Connect(function()
	local clock = os.clock()
	local dt = clamp(clock - lastFrameClock, 0, 0.1)
	lastFrameClock = clock
	hintRefreshAccum += dt
	if hintRefreshAccum >= 0.25 then
		hintRefreshAccum = 0
		pcall(refreshIdleHintVisibility)
	end
	pcall(updateWorld, dt)
	if session ~= nil and session.state == "BiteWindow" then
		pcall(updateBiteBar)
	end
	pcall(sendFightAction, dt)
end)

-- Keep UIScale in sync with viewport size changes.
local function hookViewport()
	local cam = Workspace.CurrentCamera
	if cam ~= nil then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			pcall(updateScale)
		end)
	end
	pcall(function()
		GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(function()
			pcall(updateScale)
		end)
	end)
	pcall(updateScale)
end
hookViewport()

-- ---------------------------------------------------------------------------
-- QA attributes + initial UI state
-- ---------------------------------------------------------------------------
pcall(refreshRodMountCache)
player.CharacterAdded:Connect(function()
	pcall(refreshRodMountCache)
end)
cleanupSession()
refreshCreel()
gui:SetAttribute("FishingClientReady", true)
gui:SetAttribute("FishingTouchControls", touchEnabled)
refreshGuiState()

-- Expose read-only QA state on the ScreenGui for playtests.
gui:SetAttribute("FishingHookWindow", HOOK_WINDOW)
gui:SetAttribute("FishingCastOriginMax", CAST_ORIGIN_MAX)

return nil
