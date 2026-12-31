--!nonstrict
--[[
MenuExperience - TEMPEST TIDE loading -> title -> voyage integration controller.

Stage 1 (ReplicatedFirst/MenuBoot): parchment close-up + honest essential-asset
preload + route progress.  This controller:
  1. Builds the compact 3D pirate harbor/hero-board set at MenuSceneConfig.ORIGIN
     (y = 3000) and applies warm-lantern / cool-moon menu lighting.
  2. Builds the 2D MenuUI (buttons/settings/credits/transition overlay) aligned
     to the 3D board at the reveal camera; the 3D HeroBoard renders the parchment,
     cartography and wordmark so the loading close-up fades directly into the
     physical board.
  3. On MenuSceneReady, frames the close-up under the loading art, lets the boot
     loader fade out, pulls the camera back over ~2.2 s, and staggers the menu
     options in.
  4. On Begin Voyage, runs the route-wipe/fade overlay, hands the camera/lighting
     back to gameplay, fires HandoffSignals.VoyageStarted (which starts ocean
     weather, storm audio, foley and lightning), then fades the overlay out.

Gameplay/client systems (StormOceanClient, StormLightningClient) check for the
ReplicatedFirst "Menu" folder and stay paused/silent until VoyageStarted.
]]

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
-- Return retry must remain reachable even when Game admission fails and
-- ordinary title/loading logic returns early. This overlay uses actual
-- authoritative return attributes, never a fabricated Menu mode.
task.spawn(function()
	local folder=ReplicatedStorage:WaitForChild("Menu",30)
	local module=folder and folder:WaitForChild("MenuReturnOverlay",10)
	if module then
		local ok,overlay=pcall(require,module)
		if ok and type(overlay)=="table"then pcall(overlay.Start,{Player=player,ReplicatedStorage=ReplicatedStorage})end
	end
end)
local poolDebug = Workspace:FindFirstChild("PoolDebug")
if poolDebug == nil then
	poolDebug = Instance.new("Folder")
	poolDebug.Name = "PoolDebug"
	poolDebug.Parent = Workspace
end
local function setStage(stage: string)
	pcall(function()
		poolDebug:SetAttribute("MenuStage", stage)
		Workspace:SetAttribute("StormMenuStage", stage)
	end)
end

-- Mark gameplay as menu-gated immediately (replicated client attribute shared
-- with StormOceanClient / StormLightningClient).
Workspace:SetAttribute("StormMenuActive", true)

local function ensureVoyageSignal()
	local handoff = ReplicatedFirst:FindFirstChild("HandoffSignals")
	if handoff == nil then
		handoff = Instance.new("Folder")
		handoff.Name = "HandoffSignals"
		handoff.Parent = ReplicatedFirst
	end
	local ev = handoff:FindFirstChild("VoyageStarted")
	if ev == nil or not ev:IsA("BindableEvent") then
		if ev ~= nil then ev:Destroy() end
		ev = Instance.new("BindableEvent")
		ev.Name = "VoyageStarted"
		ev.Parent = handoff
	end
	if handoff:GetAttribute("VoyageStarted") == nil then
		handoff:SetAttribute("VoyageStarted", false)
	end
	return handoff, ev
end

-- A confirmed gameplay arrival never needs the title dependencies, harbor
-- model, storm effects, music or title fade. The existing blue boot gate
-- observes the same handoff signal and still requires actual admission.
local function confirmedV12Game(): boolean
	return Workspace:GetAttribute("TT_GameplayExperience")=="SubmarineV12"
		and player:GetAttribute("VoyageMode")=="Game" and player:GetAttribute("VoyageError")==nil
end
local function directArrival(): boolean
	if not confirmedV12Game()then return false end
	local folder,signal=ensureVoyageSignal()
	Workspace:SetAttribute("StormMenuActive",false)
	folder:SetAttribute("VoyageStarted",true)
	signal:Fire()
	setStage("gameplay")
	return true
end
if directArrival()then return end

local rfMenu = ReplicatedFirst:WaitForChild("Menu", 30)
local rsMenu = ReplicatedStorage:WaitForChild("Menu", 30)
if rfMenu == nil or rsMenu == nil then
	warn("[MenuExperience] menu asset folders missing; skipping menu experience")
	Workspace:SetAttribute("StormMenuActive", false)
	return
end

if directArrival()then return end
local okA, MenuAssets = pcall(function()
	return require(rfMenu:WaitForChild("MenuAssets", 10))
end)
if not okA or type(MenuAssets) ~= "table" then
	warn("[MenuExperience] MenuAssets unavailable")
	Workspace:SetAttribute("StormMenuActive", false)
	return
end
local IMAGES = MenuAssets.menu or {}
local AUDIO = MenuAssets.audio or {}

-- Load the bundle before taking ownership of the camera, lighting or audio.
-- A missing/throwing dependency must not strand the client behind the gate.
local dependencies = {}
for _, name in ipairs({"MenuTheme", "MenuUI", "MenuAudio", "MenuSceneBuilder", "MenuSceneController", "MenuSceneConfig"}) do
	local module = rsMenu:WaitForChild(name, 10)
	local ok, result = pcall(function()
		assert(module and module:IsA("ModuleScript"), "missing ModuleScript")
		return require(module)
	end)
	if not ok or type(result) ~= "table" then
		warn("[MenuExperience] " .. name .. " unavailable: " .. tostring(result))
		setStage("dependency_failed_" .. name)
		Workspace:SetAttribute("StormMenuActive", false)
		return
	end
	dependencies[name] = result
end
local MenuTheme, MenuUI, MenuAudio = dependencies.MenuTheme, dependencies.MenuUI, dependencies.MenuAudio
local MenuSceneBuilder = dependencies.MenuSceneBuilder
local MenuSceneController = dependencies.MenuSceneController
local MenuSceneConfig = dependencies.MenuSceneConfig
local MenuStormVfx = nil
do
	local okVfx, mod = pcall(function()
		return require(rsMenu:WaitForChild("MenuStormVfx", 10))
	end)
	if okVfx then
		MenuStormVfx = mod
	else
		warn("[MenuExperience] MenuStormVfx unavailable: " .. tostring(mod))
	end
end

if directArrival()then return end
local handoffFolder, voyageEvent = ensureVoyageSignal()
-- Also mirror the standard MenuTheme handoff signals (MenuSceneReady/MainMenuVisible).
pcall(function()
	MenuTheme.ensureHandoffSignals()
end)

-- ---------------------------------------------------------------------------
-- Audio: continuous loading -> title bed (never restarted at handoff)
-- ---------------------------------------------------------------------------
local audio = nil
do
	local okAudio, err = pcall(function()
		audio = MenuAudio.new({ assets = AUDIO, volume = 0.85 })
		audio:startLoading()
	end)
	if not okAudio then
		warn("[MenuExperience] MenuAudio failed: " .. tostring(err))
		audio = nil
	end
end

-- ---------------------------------------------------------------------------
-- Storm VFX hook (optional). MenuStormVfx.luau is owned by another agent and
-- is not required by this controller. The main agent can wire VFX start/stop
-- by assigning `stormVfx` below (an object with :start()/:stop()) or replacing
-- the two hook bodies; with `stormVfx == nil` both hooks are no-ops.
-- ---------------------------------------------------------------------------
local stormVfx: any = nil

local function startStormVfx()
	if stormVfx == nil then
		return
	end
	pcall(function()
		if type(stormVfx.start) == "function" then
			stormVfx:start()
		elseif type(stormVfx.Start) == "function" then
			stormVfx:Start()
		end
	end)
end

local function stopStormVfx()
	if stormVfx == nil then
		return
	end
	pcall(function()
		if type(stormVfx.stop) == "function" then
			stormVfx:stop()
		elseif type(stormVfx.Stop) == "function" then
			stormVfx:Stop()
		end
	end)
end

local function destroyStormVfx()
	stopStormVfx()
	if stormVfx ~= nil then
		pcall(function()
			if type(stormVfx.destroy) == "function" then
				stormVfx:destroy()
			end
		end)
		stormVfx = nil
	end
end

-- ---------------------------------------------------------------------------
-- 3D harbor / hero-board scene (built locally at isolated ORIGIN)
-- ---------------------------------------------------------------------------
-- Pause hidden geometry only while the exact blue loader's full-screen
-- background is actually opaque. Missing/unexpected/fading covers retain
-- the original animation behavior even if the title never gets a signal.
local function opaqueTitleCover()
	if Workspace:GetAttribute("TT_GameplayExperience")~="SubmarineV12"then return nil end
	local pg=player:FindFirstChildOfClass("PlayerGui")
	local gui=pg and pg:FindFirstChild("BootScreen")
	if not gui or not gui:IsA("ScreenGui")then return nil end
	local root=gui:FindFirstChild("BootRoot")
	local bg=root and root:FindFirstChild("FullScreenBackground")
	if not root or not root:IsA("GuiObject")or not bg or not bg:IsA("Frame")then return nil end
	local isCanvas=root:IsA("CanvasGroup")
	local function covered()
		return gui.Parent==pg and gui.Enabled and root.Parent==gui and root.Visible
			and bg.Parent==root and bg.Visible and bg.BackgroundTransparency==0
			and (not isCanvas or (root :: CanvasGroup).GroupTransparency==0)
	end
	return if covered()then covered else nil
end

local camera = Workspace.CurrentCamera
local scene = nil
local sceneController = nil
do
	local okScene, err = pcall(function()
		scene = MenuSceneBuilder.build(Workspace, IMAGES)
		local cover=opaqueTitleCover()
		sceneController = MenuSceneController.new(scene, {
			reducedMotion = false,
			autoCameraIdle = true,
			sceneMotionPaused=cover~=nil,
			sceneMotionCover=cover,
		})
		sceneController:applyLighting()
		sceneController:setCameraAtClose(camera)
	end)
	if not okScene then
		warn("[MenuExperience] MenuScene failed: " .. tostring(err))
		scene = nil
		sceneController = nil
	end
end

-- Title-screen storm weather VFX: skybox storm clouds (no 3D clouds), rain,
-- visible pooled-beam lightning, sky/lighting flash pulses and 2D thunder.
if MenuStormVfx ~= nil and camera ~= nil then
	local skyFaces = nil
	local okSky, SkyCfg = pcall(function()
		local shared = ReplicatedStorage:WaitForChild("OceanShared", 10)
		return shared ~= nil and require(shared:WaitForChild("StormSkyConfig", 10)) or nil
	end)
	if okSky and type(SkyCfg) == "table" then
		if type(SkyCfg.SkyFacesTitle) == "table" then
			skyFaces = SkyCfg.SkyFacesTitle
		elseif type(SkyCfg.SkyFaces) == "table" then
			skyFaces = SkyCfg.SkyFaces
		end
	end
	local okVfx, vfx = pcall(function()
		return MenuStormVfx.new(camera, {
			skyBase = if skyFaces ~= nil then skyFaces.base else nil,
			skyFlash = if skyFaces ~= nil then skyFaces.flash else nil,
			seed = 31337,
			reducedMotion = false,
		})
	end)
	if okVfx and vfx ~= nil then
		stormVfx = vfx
	else
		warn("[MenuExperience] MenuStormVfx failed: " .. tostring(vfx))
		stormVfx = nil
	end
end

-- ---------------------------------------------------------------------------
-- 2D title UI (buttons overlay the 3D HeroBoard; 3D board carries the art)
-- ---------------------------------------------------------------------------
local menu = nil
local voyaging = false
local revealed = false
local titleConnections = {}
local titleClouds = {}
local function trackTitle(connection)
	if connection then
		if voyaging then connection:Disconnect() else table.insert(titleConnections, connection) end
	end
end
local function suppressTitleCloud(child)
	if not voyaging and child:IsA("Clouds") and child.Enabled then
		titleClouds[child] = true
		child.Enabled = false
	end
end
local function releaseTitleObservers()
	for _, connection in ipairs(titleConnections) do connection:Disconnect() end
	table.clear(titleConnections)
	for cloud in pairs(titleClouds) do
		if cloud.Parent ~= nil and cloud.Enabled == false then cloud.Enabled = true end
	end
	table.clear(titleClouds)
end
script.Destroying:Connect(releaseTitleObservers)

-- Runtime mode (contract): Workspace.VoyageRuntimeMode ("Menu" | "Lobby" | "Game")
-- with the per-player VoyageMode attribute set by the server after validation.
-- Also checks Workspace.VoyageMode and the early GetJoinData TeleportData so a
-- reserved-server arrival switches to the blue loading gate even if the server
-- attributes arrive a beat later.
local function getVoyageMode(): string?
	local attr = player:GetAttribute("VoyageMode")
	if (attr == "Lobby" or attr == "Game") and player:GetAttribute("VoyageError")==nil then
		return attr
	end
	if Workspace:GetAttribute("TT_GameplayExperience")=="SubmarineV12" then return nil end
	local wsMode = Workspace:GetAttribute("VoyageRuntimeMode")
	if wsMode == "Lobby" or wsMode == "Game" then
		return wsMode
	end
	local wsLegacy = Workspace:GetAttribute("VoyageMode")
	if wsLegacy == "Lobby" or wsLegacy == "Game" then
		return wsLegacy
	end
	local teleportMode: string? = nil
	pcall(function()
		if type(player.GetJoinData) == "function" then
			local joinData = player:GetJoinData()
			if type(joinData) == "table" and type(joinData.TeleportData) == "table" then
				local mode = joinData.TeleportData.mode
				if mode == "Solo" or mode == "Multiplayer" then
					teleportMode = "Game"
				elseif mode == "MultiplayerLobby" or mode == "Lobby" then
					teleportMode = "Lobby"
				end
			end
		end
	end)
	return teleportMode
end

local function getMenuBootLoader(): any
	local ok, mod = pcall(function()
		return require(ReplicatedFirst.Menu:WaitForChild("MenuBootLoader", 5))
	end)
	if ok and type(mod) == "table" then
		return mod
	end
	return nil
end

-- Switches an existing BootLoader overlay to the blue arrival variant and
-- keeps it visible through fireVoyage()/gameplay startup. If the boot loader
-- already faded (timeout / direct Studio entry), shows a blue overlay that
-- runs the gameplay arrival gate so the splash still covers world loading.
local function activateGameArrivalLoading()
	local bl = getMenuBootLoader()
	if bl == nil then
		return
	end
	local switched = false
	if type(bl.enterArrivalMode) == "function" then
		local okCall, result = pcall(bl.enterArrivalMode, "Game")
		switched = okCall and result == true
	end
	if not switched and type(bl.setVariant) == "function" then
		pcall(bl.setVariant, "blue")
	end
	if type(bl.ensureGameArrivalGate) == "function" then
		pcall(bl.ensureGameArrivalGate, {
			message = "Sailing to your server…",
			routeText = "PREPARING THE VOYAGE",
			assets = IMAGES,
		})
		return
	end
	local active = false
	if type(bl.isActive) == "function" then
		local okActive, isActive = pcall(bl.isActive)
		active = okActive and isActive == true
	end
	if not active and type(bl.showBlueOverlay) == "function" then
		pcall(bl.showBlueOverlay, {
			message = "Sailing to your server…",
			routeText = "PREPARING THE VOYAGE",
			gateGameplay = true,
			gateReason = "gameplay-arrival",
			assets = IMAGES,
		})
	end
end

local function activateLobbyLoading()
	local bl = getMenuBootLoader()
	if bl == nil then
		return
	end
	if type(bl.enterArrivalMode) == "function" then
		local okCall, result = pcall(bl.enterArrivalMode, "Lobby")
		if okCall and result == true then
			return
		end
	end
	if type(bl.setVariant) == "function" then
		pcall(bl.setVariant, "blue")
	end
end

local function applySettings(settings, key)
	if audio ~= nil and type(settings) == "table" then
		pcall(function()
			audio:setVolumeCategory("music", settings.MusicVolume)
			audio:setVolumeCategory("effects", settings.SfxVolume)
			audio:setVolumeCategory("ambience", settings.AmbienceVolume)
			-- MenuAudio:setWaveVariant("Splash A" | "Splash B" | "Splash C")
			if settings.WaveSound ~= nil then
				audio:setWaveVariant(settings.WaveSound)
			end
		end)
	end
	if sceneController ~= nil and type(settings) == "table" then
		pcall(function()
			sceneController:setReducedMotion(settings.ReducedMotion == true)
		end)
	end
	if stormVfx ~= nil and type(settings) == "table" then
		pcall(function()
			stormVfx:setReducedMotion(settings.ReducedMotion == true)
		end)
	end
	pcall(function()
		Workspace:SetAttribute("MenuGraphics", settings and settings.Graphics)
		Workspace:SetAttribute("MenuWaveSound", settings and settings.WaveSound)
		Workspace:SetAttribute("MenuSubtitles", settings and settings.Subtitles)
	end)
end

local function hideUiBoardArt()
	if menu == nil or menu.elements == nil then
		return
	end
	-- The 3D HeroBoard already renders parchment/cartography/wordmark/emblem so
	-- the loading close-up transitions seamlessly into the physical board.
	local board = menu.elements.board
	if board ~= nil then
		local hiddenNames = {
			BoardShadow = true,
			FrameOrnament = true,
			InnerTrim = true,
			ParchmentImage = true,
			CartographyOverlay = true,
			BoardFrame = true,
			TitleLogoImage = true,
			TaglineLabel = true,
			BoardHeading = true,
		}
		for _, child in ipairs(board:GetChildren()) do
			if child:IsA("GuiObject") and hiddenNames[child.Name] then
				pcall(function()
					child.Visible = false
				end)
			end
		end
		if menu.elements.boardFrame ~= nil then
			for _, d in ipairs(menu.elements.boardFrame:GetDescendants()) do
				if d:IsA("GuiObject") then
					pcall(function()
						d.Visible = false
					end)
				end
			end
			pcall(function()
				menu.elements.boardFrame.Visible = false
			end)
		end
	end
end

-- Align the invisible 2D layout canvas (which positions the options) to the
-- actual screen-space rectangle of the 3D HeroBoard at the current camera.
local lastPlacementKey = ""
local function updateBoardPlacement()
	local camera = Workspace.CurrentCamera
	if menu == nil or menu.elements == nil or camera == nil or scene == nil then
		return
	end
	local guiInset = game:GetService("GuiService"):GetGuiInset()
	local vpSize = camera.ViewportSize
	local safeLeft = guiInset.X or 0
	local safeTop = guiInset.Y or 0
	local artPart = scene.boardSurface ~= nil and scene.boardSurface.Parent or nil
	if artPart == nil or not artPart:IsA("BasePart") then
		return
	end
	local boardCfg = MenuSceneConfig.Board
	-- The Parchment part is centred on the frame's inner opening, which is offset
	-- from the outer frame centre (thicker top border; tiny x shift after the 180
	-- deg Y rotation). Project the real outer frame rectangle in board space.
	local halfW = (boardCfg.Width or 19.186) * 0.5
	local halfH = (boardCfg.Height or 14.0) * 0.5
	local openCx = if boardCfg.OpeningCenter ~= nil then boardCfg.OpeningCenter.X else 0
	local openCy = if boardCfg.OpeningCenter ~= nil then boardCfg.OpeningCenter.Y else 0
	local cf = artPart.CFrame
	local minX, minY = math.huge, math.huge
	local maxX, maxY = -math.huge, -math.huge
	for _, sx in ipairs({ -1, 1 }) do
		for _, sy in ipairs({ -1, 1 }) do
			local world = cf:PointToWorldSpace(Vector3.new(sx * halfW - openCx, sy * halfH - openCy, 0))
			local vp = camera:WorldToViewportPoint(world)
			-- WorldToViewportPoint is full-viewport; the ScreenGui's safe-area
			-- canvas starts below the CoreUI topbar inset (58 px on desktop).
			local vx = vp.X - safeLeft
			local vy = vp.Y - safeTop
			if vx < minX then minX = vx end
			if vx > maxX then maxX = vx end
			if vy < minY then minY = vy end
			if vy > maxY then maxY = vy end
		end
	end
	if maxX <= minX or maxY <= minY then
		return
	end
	local probe = menu.elements.probe
	local px, py, pw, ph
	if probe ~= nil and probe.AbsoluteSize.X > 10 and probe.AbsoluteSize.Y > 10 then
		px, py = probe.AbsolutePosition.X, probe.AbsolutePosition.Y
		pw, ph = probe.AbsoluteSize.X, probe.AbsoluteSize.Y
	else
		px, py, pw, ph = 0, 0, vpSize.X - safeLeft, vpSize.Y - safeTop
	end
	-- Guard against a resize race where the camera reports the new viewport
	-- while the safe-area probe still reports the old width/height.
	local expectW = vpSize.X - safeLeft
	local expectH = vpSize.Y - safeTop
	if math.abs(pw - expectW) > 2 and expectW > 10 then
		pw = expectW
	end
	if math.abs(ph - expectH) > 2 and expectH > 10 then
		ph = expectH
	end
	local cx = ((minX + maxX) * 0.5 - px) / pw
	local cy = ((minY + maxY) * 0.5 - py) / ph
	local w = (maxX - minX) / pw
	local h = (maxY - minY) / ph
	cx = math.clamp(cx, 0.02, 0.98)
	cy = math.clamp(cy, 0.02, 0.98)
	-- The 3D board is straightened at the source (zero roll, camera-aligned yaw),
	-- so the 2D buttons and voyage pages stay perfectly level.
	local tiltDeg = 0
	local key = string.format("%.3f|%.3f|%.3f|%.3f|%.2f|%d|%d", cx, cy, w, h, tiltDeg, math.floor(vpSize.X), math.floor(vpSize.Y))
	if key == lastPlacementKey then
		return
	end
	lastPlacementKey = key
	pcall(function()
		menu:setBoardPlacement({
			center = Vector2.new(cx, cy),
			widthScale = w,
			heightScale = h,
			rotation = tiltDeg,
		})
		hideUiBoardArt()
		-- MenuUI:applyResponsive owns the title overlay anchors now: option rows sit
		-- just below the 3D wordmark with a fit guard keeping the stack inside the
		-- parchment on short canvases. Do not override opts.Position here.
	end)
end

local function fireVoyage()
	if voyaging then
		return
	end
	voyaging = true
	setStage("voyage")
	stopStormVfx()
	local reduced = menu ~= nil and menu:isReducedMotion() or false

	if menu == nil or confirmedV12Game() then
		if menu~=nil then pcall(function()menu:destroy()end);menu=nil end
		-- Fallback if UI failed or authoritative V1.2 arrival: hand straight over to gameplay. The normal
		-- title fade callback never runs on this branch; explicitly release the
		-- old audio owner before un-gating the gameplay theme.
		if audio ~= nil then
			pcall(function() audio:destroy() end)
			audio = nil
		end
		pcall(function()
			if sceneController ~= nil then
				sceneController:restoreLighting()
				sceneController:restoreGameplayCamera(nil, player.Character)
				sceneController:setSceneVisible(false)
			end
		end)
		destroyStormVfx()
		releaseTitleObservers()
		Workspace:SetAttribute("StormMenuActive", false)
		handoffFolder:SetAttribute("VoyageStarted", true)
		pcall(function()
			voyageEvent:Fire()
		end)
		if sceneController ~= nil then
			pcall(function() sceneController:destroy() end)
			sceneController = nil
		end
		setStage("gameplay")
		return
	end

	if audio ~= nil then
		pcall(function()
			audio:playUi("confirm")
			audio:beginVoyage(function()
				if audio ~= nil then
					pcall(function()
						audio:destroy()
					end)
					audio = nil
				end
			end)
		end)
	end

	local completed=false
	local function completeHandoff()
		if completed then return end
		completed=true
		-- Screen is fully covered by the Midnight overlay: perform handoff.
		pcall(function()
			if sceneController ~= nil then
				sceneController:restoreLighting()
				sceneController:restoreGameplayCamera(nil, player.Character)
				sceneController:setSceneVisible(false)
			end
		end)
		destroyStormVfx()
		releaseTitleObservers()
		Workspace:SetAttribute("StormMenuActive", false)
		handoffFolder:SetAttribute("VoyageStarted", true)
		pcall(function()
			voyageEvent:Fire()
		end)
		-- Give StormWeather/StormAudio a moment to initialize behind the cover.
		task.wait(if reduced then 0.08 else 0.32)
		local overlay = menu and menu.elements and menu.elements.transitionOverlay
		if overlay ~= nil then
			local fadeOut = TweenService:Create(
				overlay,
				TweenInfo.new(if reduced then 0.12 else 0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ BackgroundTransparency = 1 }
			)
			fadeOut:Play()
			task.wait(if reduced then 0.14 else 0.58)
		end
		pcall(function()
			menu:destroy()
		end)
		menu = nil
		pcall(function()
			if sceneController ~= nil then
				sceneController:destroy()
			end
			sceneController = nil
		end)
		setStage("gameplay")
	end
	local ok,tween=pcall(function()return menu:fadeOutForVoyage(if reduced then .12 else 1.0,reduced,completeHandoff)end)
	if not ok or tween==nil then completeHandoff()
	else task.delay(if reduced then .5 else 1.5,completeHandoff)end
end

do
	local okUi, err = pcall(function()
		menu = MenuUI.new({
			assets = IMAGES,
			hasSave = false,
			hideAfterVoyage = false,
			onUiSound = function(name)
				if audio ~= nil then
					audio:playUi(name)
				end
			end,
			onSettingsChanged = applySettings,
			onVoyagePage = function(pageId)
				if sceneController ~= nil then
					pcall(function()
						sceneController:setBoardLogoVisible(pageId == nil)
					end)
				end
			end,
			-- BEGIN VOYAGE opens CHOOSE YOUR VOYAGE on the same parchment board;
			-- solo/lobby remotes are fired from MenuUI's voyage pages.
			onBeginVoyage = function(controller)
				if controller ~= nil then
					pcall(function()
						controller:openVoyageChoose()
					end)
				elseif menu ~= nil then
					pcall(function()
						menu:openVoyageChoose()
					end)
				end
			end,
		})
		-- Align the button layout to the 3D HeroBoard frame at the reveal camera.
		-- (19.186 x 14.0 outer frame projected at the reveal camera ≈ 0.44 x 0.595
		-- of the safe-area viewport; updateBoardPlacement refines this once the
		-- scene exists.)
		menu:setBoardPlacement({
			center = Vector2.new(0.485, 0.392),
			widthScale = 0.44,
			heightScale = 0.595,
		})
		hideUiBoardArt()
		local s = menu:getSettings()
		applySettings(s)
	end)
	if not okUi then
		warn("[MenuExperience] MenuUI failed: " .. tostring(err))
		menu = nil
		-- No controlled reveal in this fallback: preserve its original motion.
		if sceneController then pcall(function()sceneController:setSceneMotionPaused(false)end)end
	end
end

-- ---------------------------------------------------------------------------
-- Reveal choreography
-- ---------------------------------------------------------------------------
local function reveal()
	if revealed or voyaging then
		return
	end
	-- Title branch must never reveal ahead of the loader's strict content gate.
	do
		local bl = getMenuBootLoader()
		if bl ~= nil and type(bl.isGateReady) == "function" and type(bl.isActive) == "function" then
			local okActive, active = pcall(bl.isActive)
			if okActive and active == true then
				local gateStart = os.clock()
				while os.clock() - gateStart < 120 do
					if revealed or voyaging then
						return
					end
					local okReady, ready = pcall(bl.isGateReady)
					if okReady and ready == true then
						break
					end
					local okStill, stillActive = pcall(bl.isActive)
					if not okStill or stillActive ~= true then
						break
					end
					task.wait(0.1)
				end
			end
		end
	end
	if voyaging or revealed then return end
	revealed = true
	setStage("reveal")
	local reduced = menu ~= nil and menu:isReducedMotion() or false
	local cam = Workspace.CurrentCamera or camera

	if sceneController ~= nil then
		pcall(function()
			sceneController:setCameraAtClose(cam)
			-- The blue loading cover remains active during the original .12s
			-- pre-roll. Start visible motion now, using its unchanged clock.
			sceneController:setSceneMotionPaused(false)
		end)
	end
	if menu ~= nil then
		-- Keep the 2D board art hidden; show the button layer staged.
		hideUiBoardArt()
		menu:showMenu({ revealOptions = false })
	end
	-- Let the live 3D close-up render beneath the loading art before fading.
	task.wait(0.12)
	if voyaging then return end
	if menu ~= nil then
		pcall(function()
			menu:notifyMenuVisible()
		end)
	end
	if audio ~= nil then
		pcall(function()
			audio:startMenuReveal(reduced and 0.6 or 2.4)
			audio:setInteractive(true)
		end)
	end
	local pullDuration = if reduced then 0.1 else 2.2
	if sceneController ~= nil then
		pcall(function()
			sceneController:moveCameraToReveal(cam, pullDuration, reduced)
		end)
	end
	if not reduced then
		task.wait(pullDuration + 0.12)
	end
	if voyaging then return end
	updateBoardPlacement()
	if getVoyageMode() == "Lobby" then
		-- Lobby place: skip the title confirmation and open the Crew Lobby page.
		if menu ~= nil then
			pcall(function()
				menu:openVoyageCrewRoom()
			end)
		end
		setStage("lobby")
		startStormVfx()
	else
		if menu ~= nil then
			pcall(function()
				menu:revealMenuOptions(if reduced then 0 else 0.075, reduced)
			end)
			task.wait(0.05)
			if voyaging then return end
			updateBoardPlacement()
		end
		setStage("title")
		startStormVfx() -- optional MenuStormVfx hook (no-op until wired)
	end
end

if menu ~= nil then
	trackTitle(menu:bindSceneReady(reveal))
	-- Keep the 2D option overlay locked to the projected 3D board through
	-- camera pull-back, window resizes, and safe-area updates.
	local terrain = Workspace:FindFirstChild("Terrain")
	if terrain ~= nil then
		trackTitle(terrain.ChildAdded:Connect(suppressTitleCloud))
		for _, child in ipairs(terrain:GetChildren()) do suppressTitleCloud(child) end
	end

	local alignAccum = 0
	local lastCamera = Workspace.CurrentCamera
	local lastViewport = if lastCamera ~= nil then lastCamera.ViewportSize else Vector2.zero
	trackTitle(RunService.Heartbeat:Connect(function(dt)
		if voyaging or menu == nil or sceneController == nil then
			return
		end
		-- After the reveal settles, keep the 2D overlay fixed. The camera's
		-- idle breathing should sway the 3D board only; re-projecting every
		-- 0.2 s made the buttons creep pixel-by-pixel left/right.
		if revealed then
			local camera = Workspace.CurrentCamera
			if camera ~= nil and (camera ~= lastCamera or camera.ViewportSize ~= lastViewport) then
				lastCamera = camera
				lastViewport = camera.ViewportSize
				updateBoardPlacement()
			end
			return
		end
		alignAccum += math.min(dt, 0.1)
		if alignAccum >= 0.2 then
			alignAccum = 0
			updateBoardPlacement()
		end
	end))
	-- Safety fallback if the boot loader timed out / signal was missed. It must
	-- not bypass the loader content gate: wait until the gate is ready (or the
	-- boot loader is gone) before revealing.
	task.spawn(function()
		for _ = 1, 1500 do
			if revealed or voyaging then
				return
			end
			local bl = getMenuBootLoader()
			if bl == nil or type(bl.isGateReady) ~= "function" then
				break
			end
			local okReady, ready = pcall(bl.isGateReady)
			if okReady and ready == true then
				break
			end
			task.wait(0.1)
		end
		if not revealed and not voyaging then
			reveal()
		end
	end)
end

-- ---------------------------------------------------------------------------
-- Voyage runtime-mode routing
--   Lobby place -> reveal() opens the Crew Lobby page instead of the title.
--   Game place  -> skip the title entirely and complete the voyage handoff.
-- ---------------------------------------------------------------------------
local function handleVoyageMode(mode: string?)
	if voyaging then
		return
	end
	if mode == "Game" then
		-- Keep the blue loading overlay up through fireVoyage()/gameplay startup;
		-- the BootLoader's arrival gate fades it once world roots + ocean/weather
		-- telemetry + Sky/Atmosphere are ready (never destroy it early here).
		activateGameArrivalLoading()
		fireVoyage()
	elseif mode == "Lobby" then
		if not revealed then
			activateLobbyLoading()
		elseif menu ~= nil then
			pcall(function()
				menu:showMenu({ revealOptions = false })
				menu:openVoyageCrewRoom()
			end)
			setStage("lobby")
		end
	end
end

pcall(function()
	trackTitle(player:GetAttributeChangedSignal("VoyageMode"):Connect(function()
		handleVoyageMode(getVoyageMode())
	end))
	trackTitle(Workspace:GetAttributeChangedSignal("VoyageRuntimeMode"):Connect(function()
		handleVoyageMode(getVoyageMode())
	end))
	trackTitle(Workspace:GetAttributeChangedSignal("VoyageMode"):Connect(function()
		handleVoyageMode(getVoyageMode())
	end))
end)

if getVoyageMode() == "Game" then
	-- Game place (Solo / Multiplayer reserved server): no title, straight to gameplay.
	-- Switch the boot overlay to the blue variant and let its arrival gate keep it
	-- visible until gameplay systems are ready, then fade.
	activateGameArrivalLoading()
	pcall(function()
		fireVoyage()
	end)
	-- The server may set VoyageMode slightly after this script starts; also react
	-- to the runtime-mode attribute/player attribute changes once.
	task.defer(function()
		if not voyaging then
			activateGameArrivalLoading()
			pcall(function()
				fireVoyage()
			end)
		end
	end)
elseif getVoyageMode() == "Lobby" then
	-- Lobby arrival: blue loading gate through the menu-scene content gate; reveal
	-- opens the Crew Lobby page once MenuSceneReady fires.
	activateLobbyLoading()
end

-- Expose minimal handles for QA/automation (e.g., firing Begin Voyage).
shared.TempestMenu = {
	getMenu = function() return menu end,
	getSceneController = function() return sceneController end,
	beginVoyage = fireVoyage,
	openVoyageChoose = function()
		if menu ~= nil then
			pcall(function()
				menu:openVoyageChoose()
			end)
		end
	end,
	openVoyageCrewRoom = function()
		if menu ~= nil then
			pcall(function()
				menu:openVoyageCrewRoom()
			end)
		end
	end,
	reveal = reveal,
	-- Storm VFX wiring (MenuStormVfx, owned by another agent): pass an object
	-- exposing :start() / :stop(); startStormVfx/stopStormVfx will drive it.
	setStormVfx = function(vfx) stormVfx = vfx end,
	getStormVfx = function() return stormVfx end,
	startStormVfx = startStormVfx,
	stopStormVfx = stopStormVfx,
}
do
	local qa = Instance.new("BindableEvent")
	qa.Name = "QABeginVoyage"
	qa.Parent = handoffFolder
	qa.Event:Connect(function(direct)
		-- Default: open CHOOSE YOUR VOYAGE (title BEGIN VOYAGE flow).
		-- Fire with `true` to run the direct voyage handoff (legacy QA / Game mode).
		if direct == true then
			fireVoyage()
		elseif menu ~= nil then
			pcall(function()
				menu:openVoyageChoose()
			end)
		end
	end)
	local qaSettings = Instance.new("BindableEvent")
	qaSettings.Name = "QAOpenSettings"
	qaSettings.Parent = handoffFolder
	qaSettings.Event:Connect(function()
		if menu ~= nil then
			menu:openSettings()
		end
	end)
	local qaCredits = Instance.new("BindableEvent")
	qaCredits.Name = "QAOpenCredits"
	qaCredits.Parent = handoffFolder
	qaCredits.Event:Connect(function()
		if menu ~= nil then
			menu:openCredits()
		end
	end)
	local qaClose = Instance.new("BindableEvent")
	qaClose.Name = "QAClosePanel"
	qaClose.Parent = handoffFolder
	qaClose.Event:Connect(function()
		if menu ~= nil then
			menu:closePanel()
		end
	end)
end
pcall(function()
	poolDebug:SetAttribute("MenuInstalled", true)
	poolDebug:SetAttribute("MenuStage", "loading")
end)
