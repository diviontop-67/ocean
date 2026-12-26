--!nonstrict
-- The explicit V1.2 place never starts this legacy gameplay owner.
if game:GetService("Workspace"):GetAttribute("TT_GameplayExperience") == "SubmarineV12" then return end
--[[
ShipClient - LocalScript entry point for the TEMPEST TIDE ship experience.

Flow:
  1. If ReplicatedFirst.Menu / MenuBoot exists, wait for the menu handoff
     (ReplicatedFirst.HandoffSignals attribute VoyageStarted == true).
  2. Wait for Workspace.ExistingShip and TempestTide.Remotes.
  3. Require ShipShared (ShipConfig, ShipCameraController, ShipAudioController,
     ShipWakeController, ShipHud) + OceanShared (WaterSurfaceSampler, PhysicsUnits).
  4. Build the client ship handle, start camera / audio / wake / HUD, then fire
     ShipIntroReady:FireServer() once.
  5. React to IntroStateChanged + Workspace ShipIntroState and impact remotes.
  6. Cross-device helm input while the local Humanoid occupies
     ExistingShip.Seats.Helm: keyboard A/D rudder, Q/E sail trim, Space brake,
     X leave helm (W/S throttle only when Controls.AuxMotorEnabled is true);
     gamepad left stick (rudder, + throttle only with aux motor), triggers or
     shoulders (trim), B (brake); touch helm cluster from ShipHud. Payload is
     exactly {Throttle, Rudder, SailTrim, Brake}, sent at <= 10 Hz while changed
     or held, plus a zero payload on release/unseat; never when not helm.
     Camera gestures (right mouse, right stick, touch camera region) never feed
     helm input. QA state is exposed as PlayerGui attributes (ShipHelm*,
     ShipHud*, ShipCamera*).
]]

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer

local MENU_PROBE_SECONDS = 5
local HANDOFF_WAIT_RETRY = 30
local HANDOFF_SOFT_WARN_SECONDS = 300

local function hasMenuStack()
	return ReplicatedFirst:FindFirstChild("Menu") ~= nil or ReplicatedFirst:FindFirstChild("MenuBoot") ~= nil
end

-- Title-menu gate: blocks ShipClient (controllers + ShipIntroReady) until the
-- menu handoff completes, or returns only for a genuine game place (no menu
-- stack present after a replication grace window).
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
			warn("[ShipClient] still waiting for title menu VoyageStarted handoff; intro held")
		end
		task.wait(0.1)
	end
end

local function requireFrom(folder, name, timeout)
	if folder == nil then
		return nil
	end
	local mod = folder:WaitForChild(name, timeout or 15)
	if mod == nil then
		warn("[ShipClient] missing module: " .. tostring(name))
		return nil
	end
	local ok, res = pcall(require, mod)
	if not ok then
		warn("[ShipClient] require " .. tostring(name) .. " failed: " .. tostring(res))
		return nil
	end
	return res
end

waitForMenuHandoff()

local shipModel = Workspace:WaitForChild("ExistingShip", 60)
if shipModel == nil then
	warn("[ShipClient] ExistingShip not found; ship client not started")
	return
end
local tempestTide = ReplicatedStorage:WaitForChild("TempestTide", 30)
local remotes = tempestTide ~= nil and tempestTide:WaitForChild("Remotes", 20) or nil
local shipShared = ReplicatedStorage:WaitForChild("ShipShared", 30)
local oceanShared = ReplicatedStorage:WaitForChild("OceanShared", 30)
if remotes == nil or shipShared == nil then
	warn("[ShipClient] remotes or ShipShared missing; ship client not started")
	return
end

local ShipConfig = requireFrom(shipShared, "ShipConfig", 15)
if ShipConfig == nil then
	warn("[ShipClient] ShipConfig unavailable; ship client not started")
	return
end
local ShipCameraController = requireFrom(shipShared, "ShipCameraController", 15)
local ShipHandlingDebug = requireFrom(shipShared, "ShipHandlingDebug", 15)
local ShipAudioController = requireFrom(shipShared, "ShipAudioController", 15)
local ShipWakeController = requireFrom(shipShared, "ShipWakeController", 15)
local ShipHud = requireFrom(shipShared, "ShipHud", 15)
local WaterSurfaceSampler = requireFrom(oceanShared, "WaterSurfaceSampler", 15)
local PhysicsUnits = requireFrom(oceanShared, "PhysicsUnits", 15)

local helmInputStateRemote = remotes:WaitForChild("HelmInputState", 30)
local helmInputReleaseRemote = remotes:WaitForChild("HelmInputRelease", 30)
local introReadyRemote = remotes:WaitForChild("ShipIntroReady", 20)
local introStateRemote = remotes:WaitForChild("IntroStateChanged", 20)
local introSternRemote = remotes:WaitForChild("IntroShipSternCleared", 20)
local bowImpactRemote = remotes:WaitForChild("ShipBowImpact", 20)
local hullImpactRemote = remotes:WaitForChild("ShipHullImpact", 20)
local sternClearRemote = remotes:WaitForChild("ShipSternClear", 20)

-- Client ship handle ------------------------------------------------------------
local root = shipModel:WaitForChild("ShipRoot", 20)

-- Studio-only QA visualizer (enabled explicitly by Workspace attribute).
local handlingDebug = nil
if ShipHandlingDebug ~= nil and RunService:IsStudio() and root ~= nil then
	pcall(function()
		handlingDebug = ShipHandlingDebug.new(shipModel, root, { workspace = Workspace })
		handlingDebug:start()
	end)
end
local bowRef = root ~= nil and root:WaitForChild("BowRef", 15) or nil
local sternRef = root ~= nil and root:WaitForChild("SternRef", 15) or nil
local seatsFolder = shipModel:WaitForChild("Seats", 15)
local seatNames = {
	Helm = "HelmSeat",
	Port = "PortSeat",
	Starboard = "StarboardSeat",
	Lookout = "LookoutSeat",
}
local seats = {}
if seatsFolder ~= nil then
	for key, partName in pairs(seatNames) do
		local seat = seatsFolder:WaitForChild(partName, 10)
		if seat ~= nil then
			seats[key] = seat
		end
	end
end
local ship = {
	model = shipModel,
	root = root,
	bowRef = bowRef,
	sternRef = sternRef,
	seats = seats,
}
local helmSeat = seats.Helm

-- Controllers -------------------------------------------------------------------
local camera = nil
if ShipCameraController ~= nil then
	local ok, res = pcall(ShipCameraController.new, ship, { config = ShipConfig, player = player })
	if ok then
		camera = res
		pcall(function()
			camera:start()
		end)
	else
		warn("[ShipClient] ShipCameraController.new failed: " .. tostring(res))
	end
end

local audio = nil
if ShipAudioController ~= nil then
	local ok, res = pcall(ShipAudioController.new, { config = ShipConfig, player = player })
	if ok then
		audio = res
		pcall(function()
			audio:start()
		end)
	else
		warn("[ShipClient] ShipAudioController.new failed: " .. tostring(res))
	end
end

-- Gameplay semantic audio router (single owner: ShipAudioController one-shots).
if audio ~= nil and remotes ~= nil then
	local okAudioRemote, audioRemote = pcall(function()
		return remotes:FindFirstChild("GameplayAudioEvent") or remotes:WaitForChild("GameplayAudioEvent", 5)
	end)
	if okAudioRemote and audioRemote ~= nil and audioRemote:IsA("RemoteEvent") then
		audioRemote.OnClientEvent:Connect(function(eventName)
			if type(eventName) == "string" and audio.playEvent ~= nil then
				audio:playEvent(eventName)
			end
		end)
	end
end

local wake = nil
if ShipWakeController ~= nil then
	local ok, res = pcall(ShipWakeController.new, ship, {
		config = ShipConfig,
		sampler = WaterSurfaceSampler,
	})
	if ok then
		wake = res
		pcall(function()
			wake:start()
		end)
	else
		warn("[ShipClient] ShipWakeController.new failed: " .. tostring(res))
	end
end

local hud = nil
if ShipHud ~= nil then
	local ok, res = pcall(ShipHud.new, player, { config = ShipConfig })
	if ok then
		hud = res
		pcall(function()
			hud:start()
		end)
	else
		warn("[ShipClient] ShipHud.new failed: " .. tostring(res))
	end
end

if camera ~= nil and camera.setTouchRegionFilter ~= nil and hud ~= nil and hud.isCameraTouchAllowed ~= nil then
	pcall(function()
		camera:setTouchRegionFilter(function(pos)
			return hud:isCameraTouchAllowed(pos)
		end)
	end)
end

local playerGui = player:FindFirstChildOfClass("PlayerGui")

-- Cross-platform helm input via Input Action System (legacy polling fallback).
local inputSetup = nil
local AuxMotorEnabled = ShipConfig.Controls ~= nil and ShipConfig.Controls.AuxMotorEnabled == true
do
	-- Prefer ShipShared.ShipInputSetup (deadzone 0.06 + exponent 1.25, analog
	-- gamepad and proportional touch); keep GameplayClient fallback for older
	-- sync snapshots only.
	local setupModule = shipShared:FindFirstChild("ShipInputSetup")
	if setupModule == nil then
		local clientFolder = ReplicatedStorage:FindFirstChild("GameplayClient")
		setupModule = clientFolder ~= nil and clientFolder:FindFirstChild("ShipInputSetup") or nil
	end
	if setupModule ~= nil then
		local okReq, mod = pcall(require, setupModule)
		if okReq and type(mod) == "table" and type(mod.new) == "function" then
			local okNew, instance = pcall(mod.new, {
				hud = hud,
				player = player,
				auxMotorEnabled = AuxMotorEnabled,
				config = ShipConfig,
			})
			if okNew and type(instance) == "table" then
				inputSetup = instance
				pcall(function()
					if playerGui ~= nil then
						playerGui:SetAttribute("InputActionSystemActive", instance.Available == true)
						playerGui:SetAttribute("InputActionTouchBindings", instance.TouchBindings or 0)
					end
				end)
			end
		end
	end
end

-- Intro state handling ----------------------------------------------------------
local currentState = nil
local function applyState(state)
	if type(state) ~= "string" or state == currentState then
		return
	end
	local previous = currentState
	currentState = state
	if camera ~= nil and camera.setState ~= nil then
		pcall(function()
			camera:setState(state)
		end)
	end
	if audio ~= nil and audio.setIntroState ~= nil then
		pcall(function()
			audio:setIntroState(state)
		end)
	end
	if hud ~= nil and hud.setState ~= nil then
		pcall(function()
			hud:setState(state)
		end)
	end
	if state == "SternClearsWaterfall" and previous ~= state and wake ~= nil and wake.onSternClear ~= nil then
		pcall(function()
			wake:onSternClear()
		end)
	end
end
applyState(Workspace:GetAttribute("ShipIntroState") or "CaveIdle")

introStateRemote.OnClientEvent:Connect(function(state)
	applyState(state)
end)
Workspace:GetAttributeChangedSignal("ShipIntroState"):Connect(function()
	applyState(Workspace:GetAttribute("ShipIntroState"))
end)
introSternRemote.OnClientEvent:Connect(function()
	applyState("SternClearsWaterfall")
end)

bowImpactRemote.OnClientEvent:Connect(function(pos, strength, _score)
	local s = tonumber(strength) or 0.5
	if camera ~= nil and camera.applyImpact ~= nil then
		pcall(function()
			camera:applyImpact(s, "bow")
		end)
	end
	if wake ~= nil and wake.onImpact ~= nil then
		pcall(function()
			wake:onImpact(s, pos)
		end)
	end
	if audio ~= nil and audio.playEvent ~= nil then
		pcall(function()
			audio:playEvent("BowImpact")
		end)
	end
end)

hullImpactRemote.OnClientEvent:Connect(function(pos, strength)
	local s = tonumber(strength) or 0.4
	if camera ~= nil and camera.applyImpact ~= nil then
		pcall(function()
			camera:applyImpact(s * 0.7, "hull")
		end)
	end
	if wake ~= nil and wake.onImpact ~= nil then
		pcall(function()
			wake:onImpact(s, pos)
		end)
	end
	if audio ~= nil and audio.playEvent ~= nil then
		pcall(function()
			audio:playEvent("WaveImpact")
		end)
	end
end)

sternClearRemote.OnClientEvent:Connect(function(pos)
	if wake ~= nil and wake.onSternClear ~= nil then
		pcall(function()
			wake:onSternClear()
		end)
	end
	if audio ~= nil and audio.playEvent ~= nil then
		pcall(function()
			audio:playEvent("Stern")
		end)
	end
end)

-- Signal readiness once the client handlers are live.
pcall(function()
	introReadyRemote:FireServer()
end)

-- Helm input + HUD + gate distance loop -----------------------------------------
-- Latest-state control stream: fixed 18 Hz while seated helm (server lease is
-- 0.35 s); every sample carries the server-issued InputEpoch + sequence.
local SEND_HZ = 18
local SEND_INTERVAL = 1 / SEND_HZ
local GAMEPAD_DEADZONE = (ShipConfig.Controls and ShipConfig.Controls.RudderDeadzone) or 0.06
local GAMEPAD_RUDDER_EXPONENT = (ShipConfig.Controls and ShipConfig.Controls.RudderCurveExponent) or 1.25
local HudUpdateHz = (ShipConfig.Hud and ShipConfig.Hud.UpdateHz) or 12
local hudInterval = 1 / math.max(1, HudUpdateHz)
local hudAccum = 0
local lastPayload = nil
local lastSendTime = 0
local wasHelm = false
local inputEpoch = -1
local inputSequence = 0
local sendAccumulator = 0
local gatePos = Vector3.new(-420, 0, 270)
local gateCheckAt = 0
local ZERO_INPUT = { Throttle = 0, Rudder = 0, SailTrim = 0, Brake = 0 }
local lastSentSequence = 0
local inputScratch = { Throttle = 0, Rudder = 0, SailTrim = 0, Brake = 0 }
local LEAVE_HELM_KEY = Enum.KeyCode.X
local leaveKeyWasDown = false
local touchLeaveWasDown = false
local allowStandUntil = 0
local SHIP_HALF_LENGTH = (ShipConfig.Ship and ShipConfig.Ship.Length or 56) * 0.5
local SHIP_HALF_BEAM = (ShipConfig.Ship and ShipConfig.Ship.Beam or 18) * 0.5
local STERN_FRONT_OFFSET = 10.7
local RAMP_RUN = 1.8
local RAMP_HALF_WIDTH = 1.8
local prevShipRootCF = nil
local sternCastleChecked = false
local hasSternCastleDeck = false

local function shipHasSternCastle()
	if not sternCastleChecked then
		sternCastleChecked = true
		local ok, found = pcall(function()
			return shipModel:FindFirstChild("SternCastleDeck", true) ~= nil
		end)
		hasSternCastleDeck = ok and found == true
	end
	return hasSternCastleDeck
end

-- Ship-local deck surface height at (localX, localZ): main deck, stern castle
-- deck (placeholder) and the ramp joining them.
local function deckSurfaceLocalY(localX, localZ, deckY, halfL, hasStern)
	local mainTop = deckY + 0.25
	if not hasStern then
		return mainTop
	end
	local sternTop = deckY + 2.445
	local sternFrontZ = halfL - STERN_FRONT_OFFSET
	if localZ >= sternFrontZ then
		return sternTop
	end
	local rampStartZ = sternFrontZ - RAMP_RUN
	if localZ > rampStartZ and math.abs(localX) <= RAMP_HALF_WIDTH then
		local t = (localZ - rampStartZ) / RAMP_RUN
		return mainTop + (sternTop - mainTop) * math.clamp(t, 0, 1)
	end
	return mainTop
end
local gamepadScratch = { Throttle = 0, Rudder = 0, Trim = 0, Brake = 0 }

local function deadzoneAxis(x, y, dz)
	local mag = math.sqrt(x * x + y * y)
	if mag <= dz or mag < 1.0e-5 then
		return 0, 0
	end
	local scaled = (mag - dz) / (1 - dz)
	local inv = 1 / mag
	return x * inv * scaled, y * inv * scaled
end

local function isActionPressed(state, keyCode)
	local kp = state[keyCode]
	if kp == nil then
		return false
	end
	if kp.Pressed == true then
		return true
	end
	if kp.Position ~= nil and kp.Position.Z > 0.35 then
		return true
	end
	return false
end

-- Gamepad left stick (rudder, plus throttle only when the aux motor is enabled),
-- triggers/shoulders (sail trim), B (brake).
local function readGamepadInput(out, allowThrottle)
	out.Throttle = 0
	out.Rudder = 0
	out.Trim = 0
	out.Brake = 0
	local pads = nil
	local okPads, res = pcall(function()
		return UserInputService:GetConnectedGamepads()
	end)
	if okPads and type(res) == "table" then
		pads = res
	end
	if pads == nil then
		pads = {
			Enum.UserInputType.Gamepad1,
			Enum.UserInputType.Gamepad2,
			Enum.UserInputType.Gamepad3,
			Enum.UserInputType.Gamepad4,
		}
	end
	for _, pad in ipairs(pads) do
		local ok, state = pcall(function()
			return UserInputService:GetGamepadState(pad)
		end)
		if ok and type(state) == "table" then
			local stick = state[Enum.KeyCode.Thumbstick1]
			if stick ~= nil and stick.Position ~= nil then
				local x, y = deadzoneAxis(stick.Position.X, stick.Position.Y, GAMEPAD_DEADZONE)
				if x ~= 0 or y ~= 0 then
					local curvedX = if x == 0 then 0 else (if x < 0 then -1 else 1) * (math.abs(x) ^ GAMEPAD_RUDDER_EXPONENT)
					if allowThrottle == true then
						out.Throttle += y
					end
					out.Rudder += curvedX
				end
			end
			local trimRight = isActionPressed(state, Enum.KeyCode.ButtonR2) or isActionPressed(state, Enum.KeyCode.ButtonR1)
			local trimLeft = isActionPressed(state, Enum.KeyCode.ButtonL2) or isActionPressed(state, Enum.KeyCode.ButtonL1)
			if trimRight and not trimLeft then
				out.Trim += 1
			elseif trimLeft and not trimRight then
				out.Trim -= 1
			end
			if isActionPressed(state, Enum.KeyCode.ButtonB) then
				out.Brake = 1
			end
		end
	end
	out.Throttle = math.clamp(out.Throttle, -1, 1)
	out.Rudder = math.clamp(out.Rudder, -1, 1)
	out.Trim = math.clamp(out.Trim, -1, 1)
	return out
end

local function readWindVector()
	local wind = nil
	local okGw, gw = pcall(function()
		return Workspace.GlobalWind
	end)
	if okGw and typeof(gw) == "Vector3" then
		wind = gw
	end
	if wind == nil then
		local okAttr, attr = pcall(function()
			return Workspace:GetAttribute("GlobalWind")
		end)
		if okAttr and typeof(attr) == "Vector3" then
			wind = attr
		end
	end
	if wind == nil then
		local d = ShipConfig.Controls and ShipConfig.Controls.SailDefaultWind
		wind = if type(d) == "table" then Vector3.new(d.X or 22, d.Y or 0, d.Z or -10) else Vector3.new(22, 0, -10)
	end
	return wind
end

local function publishHelmQa(isHelm, payload)
	if playerGui == nil then
		playerGui = player:FindFirstChildOfClass("PlayerGui")
	end
	if playerGui == nil then
		return
	end
	playerGui:SetAttribute("ShipHelmActive", isHelm == true)
	playerGui:SetAttribute("ShipHelmThrottle", payload.Throttle)
	playerGui:SetAttribute("ShipHelmRudder", payload.Rudder)
	playerGui:SetAttribute("ShipHelmSailTrim", payload.SailTrim)
	playerGui:SetAttribute("ShipHelmBrake", payload.Brake)
	playerGui:SetAttribute("ShipHudState", currentState or "CaveIdle")
	if hud ~= nil and hud.gui ~= nil then
		hud.gui:SetAttribute("ShipHelmActive", isHelm == true)
		hud.gui:SetAttribute("ShipHelmThrottle", payload.Throttle)
		hud.gui:SetAttribute("ShipHelmRudder", payload.Rudder)
		hud.gui:SetAttribute("ShipHelmSailTrim", payload.SailTrim)
		hud.gui:SetAttribute("ShipHelmBrake", payload.Brake)
	end
end

-- Keyboard + gamepad + touch helm cluster merged into the exact payload
-- { Throttle, Rudder, SailTrim, Brake }.  Camera gestures (right mouse, right
-- stick, touch camera region) never enter this path, so orbiting cannot steer.
-- When Controls.AuxMotorEnabled is false (sailing brigantine), W/S, RT/LT,
-- stick-Y and touch throttle are ignored and Throttle is forced to 0 while
-- rudder, sail trim and brake keep working.
local function readHelmInput(out)
	local throttle, rudder, trim, brake = 0, 0, 0, 0

	if inputSetup ~= nil and inputSetup.Available == true then
		local actionInput = inputSetup:read()
		if AuxMotorEnabled then
			throttle += actionInput.Throttle or 0
		end
		rudder += actionInput.Rudder or 0
		trim += actionInput.SailTrim or 0
		brake = math.max(brake, actionInput.Brake or 0)
	else
		if AuxMotorEnabled then
			if UserInputService:IsKeyDown(Enum.KeyCode.W) then
				throttle += 1
			end
			if UserInputService:IsKeyDown(Enum.KeyCode.S) then
				throttle -= 1
			end
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) then
			rudder += 1
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) then
			rudder -= 1
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.E) then
			trim += 1
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.Q) then
			trim -= 1
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
			brake = 1
		end

		local gamepad = readGamepadInput(gamepadScratch, AuxMotorEnabled)
		if AuxMotorEnabled then
			throttle += gamepad.Throttle
		end
		rudder += gamepad.Rudder
		trim += gamepad.Trim
		if gamepad.Brake > brake then
			brake = gamepad.Brake
		end
	end

	if hud ~= nil and hud.getTouchInput ~= nil then
		local useHudTouch = true
		if inputSetup ~= nil and inputSetup.Available == true and (inputSetup.TouchBindings or 0) > 0 then
			-- Touch UIButton bindings already feed InputAction state.
			useHudTouch = false
		end
		if useHudTouch then
			local ok, touch = pcall(function()
				return hud:getTouchInput()
			end)
			if ok and type(touch) == "table" then
				if AuxMotorEnabled then
					throttle += touch.Throttle or 0
				end
				rudder += touch.Rudder or 0
				trim += touch.SailTrim or 0
				if (touch.Brake or 0) > brake then
					brake = touch.Brake
				end
			end
		end
	end

	out.Throttle = if AuxMotorEnabled then math.clamp(throttle, -1, 1) else 0
	out.Rudder = math.clamp(rudder, -1, 1)
	out.SailTrim = math.clamp(trim, -1, 1)
	out.Brake = math.clamp(brake, 0, 1)
	return out
end

local function payloadsEqual(a, b)
	if a == nil or b == nil then
		return false
	end
	return a.Throttle == b.Throttle and a.Rudder == b.Rudder and a.SailTrim == b.SailTrim and a.Brake == b.Brake
end

local function isNonZero(payload)
	if payload == nil then
		return false
	end
	return payload.Throttle ~= 0 or payload.Rudder ~= 0 or payload.SailTrim ~= 0 or payload.Brake ~= 0
end

local function refreshInputEpoch()
	local value = player:GetAttribute("HelmInputEpoch")
	if type(value) == "number" and value == math.floor(value) and value >= 0 then
		if value ~= inputEpoch then
			inputEpoch = value
			inputSequence = 0
			sendAccumulator = 0
		end
	end
end

local function sendHelmState(payload)
	refreshInputEpoch()
	if inputEpoch < 0 then
		return false
	end
	inputSequence = (inputSequence + 1) % 4294967296
	local toSend = {
		InputEpoch = inputEpoch,
		Sequence = inputSequence,
		Throttle = if AuxMotorEnabled then payload.Throttle else 0,
		Rudder = payload.Rudder,
		SailTrim = payload.SailTrim,
		Brake = payload.Brake,
		Mode = "Assist",
	}
	if helmInputStateRemote == nil then
		return false
	end
	local okSend = pcall(function()
		helmInputStateRemote:FireServer(toSend)
	end)
	if not okSend then
		return false
	end
	lastSentSequence = inputSequence
	return true
end

local function releaseHelmInput()
	if inputEpoch >= 0 and helmInputReleaseRemote ~= nil then
		local epochToRelease = inputEpoch
		pcall(function()
			helmInputReleaseRemote:FireServer(epochToRelease)
		end)
	end
	inputEpoch = -1
	inputSequence = 0
	sendAccumulator = 0
end

local leaveKeyWasDown = false
local touchLeaveWasDown = false
local padLeaveWasDown = false

local function readGamepadButton(button: Enum.KeyCode): boolean
	local okPads, pads = pcall(function()
		return UserInputService:GetConnectedGamepads()
	end)
	if not okPads or type(pads) ~= "table" then
		pads = {
			Enum.UserInputType.Gamepad1,
			Enum.UserInputType.Gamepad2,
			Enum.UserInputType.Gamepad3,
			Enum.UserInputType.Gamepad4,
		}
	end
	for _, pad in ipairs(pads) do
		local ok, state = pcall(function()
			return UserInputService:GetGamepadState(pad)
		end)
		if ok and type(state) == "table" and isActionPressed(state, button) then
			return true
		end
	end
	return false
end

local function refreshGatePos(now)
	if now < gateCheckAt then
		return
	end
	gateCheckAt = now + 1.0
	local introModel = Workspace:FindFirstChild("IntroSequence")
	local wf = introModel ~= nil and introModel:FindFirstChild("WaterfallSystem") or nil
	local plane = wf ~= nil and wf:FindFirstChild("WaterfallGatePlane") or nil
	if plane ~= nil and plane:IsA("BasePart") then
		gatePos = plane.Position
	end
end

local hudData = {
	Speed = 0,
	Heading = 0,
	Heel = 0,
	State = "CaveIdle",
	Rudder = 0,
	SailTrim = 0,
	WindAngle = 0,
	WindSpeed = 0,
	Brake = 0,
	HelmActive = false,
}

publishHelmQa(false, ZERO_INPUT)

RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()

	-- Helm input --------------------------------------------------------------
	local character = player.Character
	local humanoid = character ~= nil and character:FindFirstChildOfClass("Humanoid") or nil
	local isHelm = helmSeat ~= nil and humanoid ~= nil and helmSeat.Occupant == humanoid
	local displayInput = ZERO_INPUT
	if isHelm then
		wasHelm = true
		if inputSetup ~= nil then
			inputSetup:setEnabled(true)
		end
		-- Explicit leave input: X key or the touch LEAVE HELM button. Space stays
		-- the helm brake while seated; any stray jump request that would stand
		-- the character out of the seat is cleared unless a leave was requested.
		local leaveKeyDown = UserInputService:IsKeyDown(LEAVE_HELM_KEY)
		local padLeaveDown = readGamepadButton(Enum.KeyCode.ButtonX)
		local touchLeaveDown = false
		if hud ~= nil and hud.getTouchInput ~= nil then
			local okTouch, touch = pcall(function()
				return hud:getTouchInput()
			end)
			if okTouch and type(touch) == "table" then
				touchLeaveDown = touch.LeaveHelm == true
			end
		end
		local leaveRequested = (leaveKeyDown and not leaveKeyWasDown)
			or (padLeaveDown and not padLeaveWasDown)
			or (touchLeaveDown and not touchLeaveWasDown)
		leaveKeyWasDown = leaveKeyDown
		padLeaveWasDown = padLeaveDown
		touchLeaveWasDown = touchLeaveDown
		if leaveRequested then
			allowStandUntil = now + 0.6
			pcall(function()
				humanoid.Jump = true
			end)
			pcall(function()
				humanoid.Sit = false
			end)
			if hud ~= nil and hud.clearTouchInput ~= nil then
				pcall(function()
					hud:clearTouchInput()
				end)
			end
			releaseHelmInput()
			wasHelm = false
			publishHelmQa(false, ZERO_INPUT)
			lastPayload = nil
			lastSendTime = now
		elseif now > allowStandUntil then
			pcall(function()
				if humanoid.Sit then
					humanoid.Jump = false
				end
			end)
		end
		if not leaveRequested and isHelm and helmSeat.Occupant == humanoid then
			refreshInputEpoch()
			local payload = readHelmInput(inputScratch)
			displayInput = payload
			sendAccumulator += math.clamp(tonumber(dt) or 0, 0, 0.1)
			if sendAccumulator >= SEND_INTERVAL then
				-- Fixed modest cadence gives the server a freshness heartbeat even
				-- when controls are held steady; newest complete state only.
				sendAccumulator %= SEND_INTERVAL
				if sendHelmState(payload) then
					local toSend = {
						Throttle = payload.Throttle,
						Rudder = payload.Rudder,
						SailTrim = payload.SailTrim,
						Brake = payload.Brake,
					}
					lastSendTime = now
					lastPayload = toSend
					publishHelmQa(true, toSend)
				end
			elseif lastPayload == nil then
				publishHelmQa(true, payload)
			end
		end
	else
		leaveKeyWasDown = false
		touchLeaveWasDown = false
		padLeaveWasDown = false
		if inputSetup ~= nil then
			inputSetup:setEnabled(false)
		end
		if wasHelm then
			wasHelm = false
			if hud ~= nil and hud.clearTouchInput ~= nil then
				pcall(function()
					hud:clearTouchInput()
				end)
			end
			releaseHelmInput()
			publishHelmQa(false, ZERO_INPUT)
			lastPayload = nil
			lastSendTime = now
		end
	end

	-- Deck riding: keep a standing crew member attached to the moving deck.
	-- Horizontal velocity is set to the ship's own horizontal velocity plus the
	-- player's world walk input (MoveDirection * WalkSpeed), so idle crew ride
	-- with zero relative slide/creep and walking works at normal speed relative
	-- to the deck. Position is only clamped inside the inner walkable deck
	-- bounds and lifted if it ever sinks below the deck surface. Seated / helm /
	-- intro characters are never touched, and the ship is never moved.
	local deckAttached = false
	if currentState == "NormalSailing" and not isHelm and character ~= nil and humanoid ~= nil and root ~= nil
		and humanoid.Health > 0 and not humanoid.Sit and humanoid.SeatPart == nil
		and root:GetAttribute("TT_Moored") ~= true then
		local hrp = character:FindFirstChild("HumanoidRootPart")
		local okRoot, rootCF = pcall(function()
			return root.CFrame
		end)
		if hrp ~= nil and okRoot and typeof(rootCF) == "CFrame" then
			local rootVel = root.AssemblyLinearVelocity
			local moveDir = humanoid.MoveDirection
			local moveMag = math.min(moveDir.Magnitude, 1)
			local walkSpeed = if type(humanoid.WalkSpeed) == "number" and humanoid.WalkSpeed > 0 then humanoid.WalkSpeed else 16
			local moveX, moveZ = 0, 0
			if moveMag > 0.01 then
				moveX = moveDir.X * walkSpeed * moveMag / math.max(moveDir.Magnitude, 1e-4)
				moveZ = moveDir.Z * walkSpeed * moveMag / math.max(moveDir.Magnitude, 1e-4)
			end
			local localPos = rootCF:PointToObjectSpace(hrp.Position)
			local deckY = 3.0
			local okAttr, attrY = pcall(function()
				return root:GetAttribute("ShipDeckY")
			end)
			if okAttr and type(attrY) == "number" then
				deckY = attrY
			end
			local maxX = SHIP_HALF_BEAM * 0.67
			local zMin = -SHIP_HALF_LENGTH * 0.72
			local zMax = SHIP_HALF_LENGTH - 0.8
			local cx = math.clamp(localPos.X, -maxX, maxX)
			local cz = math.clamp(localPos.Z, zMin, zMax)
			local surfaceY = deckSurfaceLocalY(cx, cz, deckY, SHIP_HALF_LENGTH, shipHasSternCastle())
			local cy = localPos.Y
			local needsLift = cy < surfaceY + 2.6
			local clamped = cx ~= localPos.X or cz ~= localPos.Z
			if needsLift then
				cy = surfaceY + 3.0
			end
			if clamped or needsLift then
				local okNew, worldPos = pcall(function()
					return (rootCF * CFrame.new(cx, cy, cz)).Position
				end)
				if okNew and worldPos ~= nil then
					local rot = hrp.CFrame - hrp.Position
					pcall(function()
						hrp.CFrame = CFrame.new(worldPos) * rot
					end)
				end
			end
			local v = hrp.AssemblyLinearVelocity
			local vy = if needsLift and v.Y < 0 then 0 else v.Y
			pcall(function()
				hrp.AssemblyLinearVelocity = Vector3.new(rootVel.X + moveX, vy, rootVel.Z + moveZ)
			end)
			deckAttached = true
		end
	end
	if not deckAttached then
		prevShipRootCF = nil
	end

	-- Gate distance for audio ---------------------------------------------------
	refreshGatePos(now)
	if audio ~= nil and audio.setGateDistance ~= nil and root ~= nil then
		local pos = root.Position
		if bowRef ~= nil and bowRef.Parent ~= nil then
			local ok, worldPos = pcall(function()
				return bowRef.WorldPosition
			end)
			if ok and typeof(worldPos) == "Vector3" then
				pos = worldPos
			end
		end
		local delta = Vector3.new(pos.X - gatePos.X, 0, pos.Z - gatePos.Z)
		pcall(function()
			audio:setGateDistance(delta.Magnitude)
		end)
	end

	-- HUD ------------------------------------------------------------------------
	hudAccum += dt
	if hudAccum >= hudInterval then
		hudAccum = 0
		if root ~= nil then
			local rootCF = root.CFrame
			local velocity = root.AssemblyLinearVelocity
			local speed = velocity.Magnitude
			local look = rootCF.LookVector
			local heading = math.deg(math.atan2(-look.X, -look.Z))
			local right = rootCF.RightVector
			local heel = math.deg(math.asin(math.clamp(right.Y, -1, 1)))

			local wind = readWindVector()
			local localX = wind.X * right.X + wind.Z * right.Z
			local localZ = wind.X * look.X + wind.Z * look.Z
			local windAngle = math.deg(math.atan2(localX, localZ))
			local windSpeed = math.sqrt(wind.X * wind.X + wind.Z * wind.Z)

			hudData.Speed = speed
			hudData.Heading = heading
			hudData.Heel = heel
			hudData.State = currentState
			hudData.Rudder = displayInput.Rudder
			hudData.SailTrim = displayInput.SailTrim
			hudData.WindAngle = windAngle
			hudData.WindSpeed = windSpeed
			hudData.Brake = displayInput.Brake
			hudData.HelmActive = isHelm

			if hud ~= nil and hud.update ~= nil then
				pcall(function()
					hud:update(hudData)
				end)
			end
			publishHelmQa(isHelm, displayInput)
		end
	end
end)

-- Keep references alive for diagnostics / QA.
ship.physicsUnits = PhysicsUnits
