--!nonstrict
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
  6. Poll helm keys each Heartbeat while the local Humanoid occupies
     ExistingShip.Seats.HelmSeat and send HelmInput at <= 10 Hz while changed
     or held; send a single zero payload on release/unseat; never when not helm.
]]

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer

local function waitForMenuHandoff()
	local hasMenu = ReplicatedFirst:FindFirstChild("Menu") ~= nil or ReplicatedFirst:FindFirstChild("MenuBoot") ~= nil
	if not hasMenu then
		return
	end
	local handoff = ReplicatedFirst:WaitForChild("HandoffSignals", 30)
	if handoff == nil then
		return
	end
	if handoff:GetAttribute("VoyageStarted") == true then
		return
	end
	local startedAt = os.clock()
	while handoff:GetAttribute("VoyageStarted") ~= true and os.clock() - startedAt < 300 do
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
local ShipAudioController = requireFrom(shipShared, "ShipAudioController", 15)
local ShipWakeController = requireFrom(shipShared, "ShipWakeController", 15)
local ShipHud = requireFrom(shipShared, "ShipHud", 15)
local WaterSurfaceSampler = requireFrom(oceanShared, "WaterSurfaceSampler", 15)
local PhysicsUnits = requireFrom(oceanShared, "PhysicsUnits", 15)

local helmInputRemote = remotes:WaitForChild("HelmInput", 20)
local introReadyRemote = remotes:WaitForChild("ShipIntroReady", 20)
local introStateRemote = remotes:WaitForChild("IntroStateChanged", 20)
local introSternRemote = remotes:WaitForChild("IntroShipSternCleared", 20)
local bowImpactRemote = remotes:WaitForChild("ShipBowImpact", 20)
local hullImpactRemote = remotes:WaitForChild("ShipHullImpact", 20)
local sternClearRemote = remotes:WaitForChild("ShipSternClear", 20)

-- Client ship handle ------------------------------------------------------------
local root = shipModel:WaitForChild("ShipRoot", 20)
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
	if camera ~= nil and camera.onImpact ~= nil then
		pcall(function()
			camera:onImpact(s)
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
	if camera ~= nil and camera.onImpact ~= nil then
		pcall(function()
			camera:onImpact(s * 0.7)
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
local SEND_INTERVAL = 0.1
local HudUpdateHz = (ShipConfig.Hud and ShipConfig.Hud.UpdateHz) or 12
local hudInterval = 1 / math.max(1, HudUpdateHz)
local hudAccum = 0
local lastPayload = nil
local lastSendTime = 0
local wasHelm = false
local gatePos = Vector3.new(-420, 0, 270)
local gateCheckAt = 0
local ZERO_INPUT = { Throttle = 0, Rudder = 0, SailTrim = 0, Brake = 0 }

local function readHelmInput()
	local throttle = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.W) then
		throttle += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) then
		throttle -= 1
	end
	local rudder = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.D) then
		rudder += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) then
		rudder -= 1
	end
	local trim = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.E) then
		trim = 1
	elseif UserInputService:IsKeyDown(Enum.KeyCode.Q) then
		trim = -1
	end
	local brake = if UserInputService:IsKeyDown(Enum.KeyCode.Space) then 1 else 0
	return { Throttle = throttle, Rudder = rudder, SailTrim = trim, Brake = brake }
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

local function sendInput(payload)
	pcall(function()
		helmInputRemote:FireServer(payload)
	end)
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

RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()

	-- Helm input --------------------------------------------------------------
	local character = player.Character
	local humanoid = character ~= nil and character:FindFirstChildOfClass("Humanoid") or nil
	local isHelm = helmSeat ~= nil and humanoid ~= nil and helmSeat.Occupant == humanoid
	if isHelm then
		wasHelm = true
		local payload = readHelmInput()
		local changed = not payloadsEqual(payload, lastPayload)
		local held = isNonZero(payload) and (now - lastSendTime >= SEND_INTERVAL)
		if changed or held then
			if now - lastSendTime >= SEND_INTERVAL or lastPayload == nil then
				sendInput(payload)
				lastSendTime = now
				lastPayload = payload
			end
		end
	else
		if wasHelm then
			wasHelm = false
			if isNonZero(lastPayload) then
				sendInput(ZERO_INPUT)
			end
			lastPayload = nil
			lastSendTime = now
		end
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
		if hud ~= nil and hud.update ~= nil and root ~= nil then
			local rootCF = root.CFrame
			local velocity = root.AssemblyLinearVelocity
			local speed = velocity.Magnitude
			local look = rootCF.LookVector
			local heading = math.deg(math.atan2(-look.X, -look.Z))
			local right = rootCF.RightVector
			local heel = math.deg(math.asin(math.clamp(right.Y, -1, 1)))
			pcall(function()
				hud:update({
					Speed = speed,
					Heading = heading,
					Heel = heel,
					State = currentState,
				})
			end)
		end
	end
end)

-- Keep references alive for diagnostics / QA.
ship.physicsUnits = PhysicsUnits
