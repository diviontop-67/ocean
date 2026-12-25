--!nonstrict
--[[
ShipInputSetup - cross-platform helm input via the Input Action System plus
pure rudder-normalization helpers shared with tests.

Input contract (matches the existing GameplayClient.ShipInputSetup):
  * Keyboard A/D rudder, Q/E sail trim, Space brake, X leave helm.
  * MotorOnly actions (W/S throttle, RT/LT throttle, touch throttle buttons)
    are only bound when Controls.AuxMotorEnabled == true.
  * Gamepad left-stick X is analog rudder: radial-independent deadzone 0.06
    followed by response exponent 1.25 (overridable through
    ShipConfig.Controls.RudderDeadzone / ShipConfig.Controls.RudderCurveExponent).
  * Proportional centred touch steering is read from an optional touch API
    (opts.touchSteer function, opts.hud:getTouchSteer/getTouchAxis, or a HUD
    getTouchInput table carrying a continuous Rudder value). Digital HUD touch
    buttons keep working through their UIButton bindings.
  * Released input always returns exactly zero; no state is retained on
    setEnabled(false).
  * This module only produces helm command payloads
    { Throttle, Rudder, SailTrim, Brake } - it never writes ship physics,
    velocity or CFrames.

Pure helpers exported for Lune tests:
  ShipInputSetup.resolveRudderTuning(config)
  ShipInputSetup.normalizeRudderAxis(rawX, tuningOrConfig?, exponent?)
  ShipInputSetup.normalizeTouchAxis(raw, tuningOrConfig?)
  ShipInputSetup.normalizeTouchPosition(position01, tuningOrConfig?)
  ShipInputSetup.resolveTouchSteer(value, tuningOrConfig?)
  ShipInputSetup.readTouchSteer(source, tuningOrConfig?)
  ShipInputSetup.combineRudder(a, b, c)
]]

local ShipInputSetup = {}
ShipInputSetup.__index = ShipInputSetup

local DEFAULT_RUDDER_DEADZONE = 0.06
local DEFAULT_RUDDER_CURVE_EXPONENT = 1.25
local MAX_RUDDER_DEADZONE = 0.9
local MIN_RUDDER_EXPONENT = 0.1
local MAX_RUDDER_EXPONENT = 4.0

ShipInputSetup.DefaultRudderDeadzone = DEFAULT_RUDDER_DEADZONE
ShipInputSetup.DefaultRudderCurveExponent = DEFAULT_RUDDER_CURVE_EXPONENT

local function finiteNumber(value, fallback)
	local n = tonumber(value)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return fallback
	end
	return n
end

local function clamp(value, lo, hi)
	if value < lo then
		return lo
	elseif value > hi then
		return hi
	end
	return value
end

-- Resolve controls.RudderDeadzone / RudderCurveExponent from a ShipConfig-like
-- table, a Controls table, an already-resolved tuning table, or an explicit
-- numeric deadzone override. Missing/invalid values keep locked defaults.
function ShipInputSetup.resolveRudderTuning(config, exponentOverride)
	local rawDeadzone = nil
	local rawExponent = exponentOverride
	if type(config) == "number" then
		rawDeadzone = config
	elseif type(config) == "table" then
		local controls = config.Controls
		if type(controls) == "table" then
			rawDeadzone = controls.RudderDeadzone
			if rawDeadzone == nil then
				rawDeadzone = controls.Deadzone
			end
			rawExponent = controls.RudderCurveExponent
			if rawExponent == nil then
				rawExponent = controls.Exponent
			end
		end
		if rawDeadzone == nil then
			rawDeadzone = config.RudderDeadzone
			if rawDeadzone == nil then
				rawDeadzone = config.Deadzone
			end
		end
		if rawExponent == nil then
			rawExponent = config.RudderCurveExponent
			if rawExponent == nil then
				rawExponent = config.Exponent
			end
		end
	end
	if rawExponent == nil then
		rawExponent = exponentOverride
	end
	return {
		Deadzone = clamp(finiteNumber(rawDeadzone, DEFAULT_RUDDER_DEADZONE), 0, MAX_RUDDER_DEADZONE),
		Exponent = clamp(finiteNumber(rawExponent, DEFAULT_RUDDER_CURVE_EXPONENT), MIN_RUDDER_EXPONENT, MAX_RUDDER_EXPONENT),
	}
end

local function resolveTuning(tuningOrConfig, exponentOverride)
	return ShipInputSetup.resolveRudderTuning(tuningOrConfig, exponentOverride)
end

-- Remove the deadzone from a signed axis in [-1, 1], preserving sign and
-- rescaling the remaining travel so full deflection still reaches 1.
function ShipInputSetup.applyDeadzone(raw, deadzone)
	local x = clamp(finiteNumber(raw, 0), -1, 1)
	local dz = clamp(finiteNumber(deadzone, DEFAULT_RUDDER_DEADZONE), 0, MAX_RUDDER_DEADZONE)
	local mag = math.abs(x)
	if mag <= dz or mag < 1.0e-5 then
		return 0
	end
	local scaled = clamp((mag - dz) / math.max(1.0e-6, 1 - dz), 0, 1)
	if x < 0 then
		return -scaled
	end
	return scaled
end

-- Signed response curve: sign(x) * |x|^exponent.
function ShipInputSetup.applyCurve(raw, exponent)
	local x = clamp(finiteNumber(raw, 0), -1, 1)
	local exp = clamp(finiteNumber(exponent, DEFAULT_RUDDER_CURVE_EXPONENT), MIN_RUDDER_EXPONENT, MAX_RUDDER_EXPONENT)
	if x == 0 then
		return 0
	end
	local mag = math.abs(x) ^ exp
	if x < 0 then
		return -mag
	end
	return mag
end

-- Normalize gamepad left-stick X: deadzone removal then response exponent.
-- NaN/inf and out-of-range inputs are finite and clamped; the result is odd
-- symmetric around zero and exactly zero inside the deadzone.
function ShipInputSetup.normalizeRudderAxis(rawX, tuningOrConfig, exponentOverride)
	local tuning = resolveTuning(tuningOrConfig, exponentOverride)
	local deadzoned = ShipInputSetup.applyDeadzone(rawX, tuning.Deadzone)
	return ShipInputSetup.applyCurve(deadzoned, tuning.Exponent)
end

-- Proportional centred touch axis: deadzone removal only (linear response) so
-- touch steering stays directly proportional to finger position.
function ShipInputSetup.normalizeTouchAxis(raw, tuningOrConfig)
	local tuning = resolveTuning(tuningOrConfig)
	return ShipInputSetup.applyDeadzone(raw, tuning.Deadzone)
end

-- Centred 0..1 touch position (0.5 = centre) -> signed proportional rudder.
function ShipInputSetup.normalizeTouchPosition(position01, tuningOrConfig)
	local p = clamp(finiteNumber(position01, 0.5), 0, 1)
	return ShipInputSetup.normalizeTouchAxis((p - 0.5) * 2, tuningOrConfig)
end

-- Accept the common proportional touch payload shapes:
--   number in [-1, 1] (0 = centre), Vector2/table with signed X,
--   table { Position = 0..1 } (centred position), table { Steer = -1..1 }.
function ShipInputSetup.resolveTouchSteer(value, tuningOrConfig)
	if value == nil then
		return 0
	end
	if type(value) == "number" then
		return ShipInputSetup.normalizeTouchAxis(value, tuningOrConfig)
	end
	if type(value) == "table" or type(value) == "userdata" then
		local position = value.Position
		if type(position) == "number" then
			return ShipInputSetup.normalizeTouchPosition(position, tuningOrConfig)
		end
		if type(value.Position01) == "number" then
			return ShipInputSetup.normalizeTouchPosition(value.Position01, tuningOrConfig)
		end
		local steer = value.Steer
		if type(steer) == "number" then
			return ShipInputSetup.normalizeTouchAxis(steer, tuningOrConfig)
		end
		local x = value.X
		if type(x) == "number" then
			return ShipInputSetup.normalizeTouchAxis(x, tuningOrConfig)
		end
		local rudder = value.Rudder
		if type(rudder) == "number" then
			return ShipInputSetup.normalizeTouchAxis(rudder, tuningOrConfig)
		end
	end
	return 0
end

--- Raw signed touch axis in [-1,1] without deadzone/exponent shaping. The
--- server applies the locked deadzone/curve once; the client must not shape the
--- wire value twice for proportional touch steering.
function ShipInputSetup.resolveRawTouchSteer(value)
	if value == nil then
		return 0
	end
	if type(value) == "number" then
		return clamp(finiteNumber(value, 0), -1, 1)
	end
	if type(value) == "table" or type(value) == "userdata" then
		local position = value.Position
		if type(position) == "number" then
			return clamp((clamp(finiteNumber(position, 0.5), 0, 1) - 0.5) * 2, -1, 1)
		end
		if type(value.Position01) == "number" then
			return clamp((clamp(finiteNumber(value.Position01, 0.5), 0, 1) - 0.5) * 2, -1, 1)
		end
		for _, key in ipairs({ "Steer", "X", "Rudder" }) do
			local axis = value[key]
			if type(axis) == "number" then
				return clamp(finiteNumber(axis, 0), -1, 1)
			end
		end
	end
	return 0
end

-- Read an optional touch API (function provider, HUD method, or table).
function ShipInputSetup.readTouchSteer(source, tuningOrConfig)
	if source == nil then
		return 0
	end
	local value = nil
	if type(source) == "function" then
		local ok, res = pcall(source)
		if ok then
			value = res
		end
	elseif type(source) == "table" then
		local fn = source.getTouchSteer or source.getSteer or source.getTouchAxis or source.getAxis
		if type(fn) == "function" then
			local ok, res = pcall(fn, source)
			if ok then
				value = res
			end
		else
			value = source
		end
	end
	return ShipInputSetup.resolveTouchSteer(value, tuningOrConfig)
end

-- Sum rudder sources and clamp to the server-accepted [-1, 1] range.
function ShipInputSetup.combineRudder(...)
	local total = 0
	local args = { ... }
	for i = 1, #args do
		total += finiteNumber(args[i], 0)
	end
	return clamp(total, -1, 1)
end

-- Input Action System binding resolution (pure, exported for tests).
function ShipInputSetup.resolveActions(bindings, auxMotorEnabled)
	local out = {}
	for _, spec in ipairs((bindings and bindings.BoolActions) or {}) do
		if spec.MotorOnly ~= true or auxMotorEnabled == true then
			out[#out + 1] = spec
		end
	end
	return out
end

local function getService(name)
	if type(game) ~= "table" or type(game.GetService) ~= "function" then
		return nil
	end
	local ok, service = pcall(game.GetService, game, name)
	if ok then
		return service
	end
	return nil
end

local function findEnumItem(enumTypeName, itemName)
	if type(itemName) ~= "string" or itemName == "" then
		return nil
	end
	local ok, item = pcall(function()
		local enumType = (Enum :: any)[enumTypeName]
		if enumType == nil then
			return nil
		end
		return enumType[itemName]
	end)
	if ok and item ~= nil then
		return item
	end
	return nil
end

local function findKeyCode(name)
	-- `Enum` is a Roblox global; resolve defensively so Lune requires work.
	-- KeyCode covers keyboard keys and gamepad buttons/thumbsticks; pad device
	-- identifiers (Gamepad1..4) live on UserInputType.
	return findEnumItem("KeyCode", name) or findEnumItem("UserInputType", name)
end

local function findUserInputType(name)
	return findEnumItem("UserInputType", name)
end

local function resolveAuxMotorEnabled(opts, config)
	if type(opts.auxMotorEnabled) == "boolean" then
		return opts.auxMotorEnabled
	end
	if type(config) == "table" and type(config.Controls) == "table" then
		return config.Controls.AuxMotorEnabled == true
	end
	return false
end

local function resolveConfig(opts)
	if opts ~= nil and opts.config ~= nil then
		return opts.config
	end
	local rs = getService("ReplicatedStorage")
	if rs ~= nil then
		local ok, config = pcall(function()
			local folder = rs:FindFirstChild("ShipShared")
			local mod = folder ~= nil and folder:FindFirstChild("ShipConfig")
			if mod == nil then
				return nil
			end
			return require(mod)
		end)
		if ok and type(config) == "table" then
			return config
		end
	end
	return nil
end

local function ensureFolder(parent, name)
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function ensureAction(parent, name, actionType)
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("InputAction") then
		local ok = pcall(function()
			existing.Type = actionType
		end)
		if ok then
			return existing
		end
		existing:Destroy()
	elseif existing ~= nil then
		existing:Destroy()
	end
	local action = Instance.new("InputAction")
	action.Name = name
	local ok = pcall(function()
		action.Type = actionType
	end)
	if not ok then
		action:Destroy()
		return nil
	end
	action.Parent = parent
	return action
end

local function ensureBinding(action, name, properties)
	local existing = action:FindFirstChild(name)
	if existing ~= nil and existing:IsA("InputBinding") then
		existing:Destroy()
	end
	local binding = Instance.new("InputBinding")
	binding.Name = name
	local anySet = false
	for prop, value in pairs(properties) do
		local ok = pcall(function()
			binding[prop] = value
		end)
		if ok then
			anySet = true
		end
	end
	if not anySet then
		binding:Destroy()
		return nil
	end
	binding.Parent = action
	return binding
end

local FALLBACK_BINDINGS = {
	ContextName = "ShipContext",
	ContextPriority = 2000,
	ContextSink = true,
	BoolActions = {
		{ Action = "HelmThrottleForward", StateKey = "forward", Keyboard = "W", Gamepad = "ButtonR2", TouchButton = "ThrottleUp", MotorOnly = true },
		{ Action = "HelmThrottleReverse", StateKey = "reverse", Keyboard = "S", Gamepad = "ButtonL2", TouchButton = "ThrottleDown", MotorOnly = true },
		{ Action = "HelmRudderLeft", StateKey = "rudderLeft", Keyboard = "A", Gamepad = "DPadLeft", TouchButton = "RudderLeft" },
		{ Action = "HelmRudderRight", StateKey = "rudderRight", Keyboard = "D", Gamepad = "DPadRight", TouchButton = "RudderRight" },
		{ Action = "HelmSailIncrease", StateKey = "sailIncrease", Keyboard = "E", Gamepad = "DPadUp", TouchButton = "TrimUp" },
		{ Action = "HelmSailDecrease", StateKey = "sailDecrease", Keyboard = "Q", Gamepad = "DPadDown", TouchButton = "TrimDown" },
		{ Action = "HelmBrake", StateKey = "brake", Keyboard = "Space", Gamepad = "ButtonB", TouchButton = "Brake" },
	},
	CameraAction = "CameraRotate",
}

function ShipInputSetup.new(opts)
	opts = if type(opts) == "table" then opts else {}
	local config = resolveConfig(opts)
	local self = setmetatable({}, ShipInputSetup)
	self.config = config
	self.AuxMotorEnabled = resolveAuxMotorEnabled(opts, config)
	self.RudderTuning = ShipInputSetup.resolveRudderTuning(config)
	if opts.rudderDeadzone ~= nil or opts.rudderCurveExponent ~= nil then
		self.RudderTuning = ShipInputSetup.resolveRudderTuning(
			if opts.rudderDeadzone ~= nil then opts.rudderDeadzone else nil,
			opts.rudderCurveExponent
		)
	end
	self.Available = false
	self.State = {
		forward = false,
		reverse = false,
		rudderLeft = false,
		rudderRight = false,
		sailIncrease = false,
		sailDecrease = false,
		brake = false,
		leaveHelm = false,
	}
	self.Connections = {}
	self.Context = nil
	self.Actions = {}
	self.TouchBindings = 0
	self.KeyboardBindings = 0
	self.GamepadBindings = 0
	self.CameraAction = nil
	self.Hud = opts.hud
	self.TouchSteer = opts.touchSteer
	self.LastRawStickX = 0
	self.LastRudder = 0
	self.LastTouchRudder = 0

	local RunService = getService("RunService")
	if RunService ~= nil then
		local okServer, isServer = pcall(function()
			return RunService:IsServer()
		end)
		if okServer and isServer == true then
			return self
		end
	end
	if type(Instance) == "nil" then
		return self
	end
	local okClasses = pcall(function()
		local c = Instance.new("InputContext")
		c:Destroy()
		local a = Instance.new("InputAction")
		a:Destroy()
	end)
	if not okClasses then
		warn("[ShipInputSetup] Input Action System classes unavailable; using legacy polling fallback")
		return self
	end
	local bindingsModule = nil
	local rs = getService("ReplicatedStorage")
	if rs ~= nil then
		local okShared, sharedResult = pcall(function()
			local folder = rs:FindFirstChild("GameplayShared")
			return folder ~= nil and require(folder:FindFirstChild("ShipInputBindings"))
		end)
		if okShared and type(sharedResult) == "table" then
			bindingsModule = sharedResult
		end
	end
	if bindingsModule == nil then
		bindingsModule = FALLBACK_BINDINGS
	end

	local inputs = ensureFolder(rs, "Inputs")
	local existingCtx = inputs:FindFirstChild(bindingsModule.ContextName or "ShipContext")
	if existingCtx ~= nil then
		existingCtx:Destroy()
	end
	local context = Instance.new("InputContext")
	context.Name = bindingsModule.ContextName or "ShipContext"
	pcall(function()
		context.Priority = bindingsModule.ContextPriority or 2000
		context.Sink = bindingsModule.ContextSink ~= false
	end)
	context.Enabled = false
	context.Parent = inputs
	self.Context = context

	local Players = getService("Players")
	local playerGui = nil
	if Players ~= nil then
		pcall(function()
			local localPlayer = Players.LocalPlayer
			if localPlayer ~= nil then
				playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
			end
		end)
	end
	local function findTouchButton(name)
		if playerGui == nil then
			return nil
		end
		for _, guiName in ipairs({ "ShipHudGui", "GameplayOverlayGui" }) do
			local gui = playerGui:FindFirstChild(guiName)
			if gui ~= nil then
				local found = gui:FindFirstChild(name, true)
				if found ~= nil and found:IsA("GuiButton") then
					return found
				end
			end
		end
		return nil
	end

	local function bindAction(spec)
		local action = ensureAction(context, spec.Action, Enum.InputActionType.Bool)
		if action == nil then
			return
		end
		local kb = findKeyCode(spec.Keyboard)
		if kb ~= nil then
			local bound = ensureBinding(action, "Keyboard", { KeyCode = kb })
			if bound ~= nil then
				self.KeyboardBindings += 1
			end
		end
		local gp = findKeyCode(spec.Gamepad)
		if gp ~= nil then
			local bound = ensureBinding(action, "Gamepad", { KeyCode = gp })
			if bound ~= nil then
				self.GamepadBindings += 1
			end
		end
		if spec.TouchButton ~= nil then
			local touchButton = findTouchButton(spec.TouchButton)
			if touchButton ~= nil then
				local bound = ensureBinding(action, "Touch", { UIButton = touchButton })
				if bound ~= nil then
					self.TouchBindings += 1
				end
			end
		end
		self.Actions[spec.Action] = action
		local stateKey = spec.StateKey
		local conn = action.StateChanged:Connect(function(value)
			self.State[stateKey] = value == true
		end)
		table.insert(self.Connections, conn)
	end

	for _, spec in ipairs(ShipInputSetup.resolveActions(bindingsModule, self.AuxMotorEnabled)) do
		bindAction(spec)
	end

	-- Explicit leave-helm action (keyboard X / gamepad X), additive to the
	-- shared bindings module without changing its frozen contract.
	bindAction({
		Action = "HelmLeave",
		StateKey = "leaveHelm",
		Keyboard = "X",
		Gamepad = "ButtonX",
	})

	local camAction = ensureAction(context, bindingsModule.CameraAction or "CameraRotate", Enum.InputActionType.Direction2D)
	if camAction ~= nil then
		for bindingName, props in pairs(bindingsModule.CameraBindings or {}) do
			local code = findKeyCode(props.KeyCode)
			if code ~= nil then
				local copy = {}
				for k, v in pairs(props) do
					if k == "KeyCode" then
						copy[k] = code
					elseif k == "PrimaryModifier" and type(v) == "string" then
						local mod = findKeyCode(v)
						if mod ~= nil then
							copy[k] = mod
						end
					else
						copy[k] = v
					end
				end
				local camBound = ensureBinding(camAction, bindingName, copy)
				if camBound ~= nil then
					if bindingName == "Gamepad" or string.find(bindingName, "Gamepad", 1, true) ~= nil then
						self.GamepadBindings += 1
					else
						self.KeyboardBindings += 1
					end
				end
			end
		end
		self.CameraAction = camAction
	end

	self.Available = self.Context ~= nil
		and ((self.KeyboardBindings or 0) + (self.GamepadBindings or 0) + (self.TouchBindings or 0)) > 0
	if self.Context ~= nil and not self.Available then
		-- No InputBinding could be created (e.g. API unavailable): force legacy
		-- polling fallback instead of claiming the IAS path is active.
		pcall(function()
			self.Context.Enabled = false
		end)
	end
	return self
end

function ShipInputSetup:setEnabled(enabled)
	enabled = enabled == true
	if self.Context ~= nil then
		pcall(function()
			self.Context.Enabled = enabled
		end)
	end
	if not enabled then
		for key in pairs(self.State) do
			self.State[key] = false
		end
		self.LastRawStickX = 0
		self.LastRudder = 0
		self.LastTouchRudder = 0
	end
end

local function readGamepadStick()
	local UserInputService = getService("UserInputService")
	if UserInputService == nil then
		return 0, 0
	end
	local pads = nil
	local okPads, res = pcall(function()
		return UserInputService:GetConnectedGamepads()
	end)
	if okPads and type(res) == "table" then
		pads = res
	end
	if pads == nil then
		pads = {}
		for i = 1, 4 do
			local code = findUserInputType("Gamepad" .. i)
			if code ~= nil then
				pads[#pads + 1] = code
			end
		end
	end
	local xSum, ySum = 0, 0
	for _, pad in ipairs(pads) do
		local ok, state = pcall(function()
			return UserInputService:GetGamepadState(pad)
		end)
		if ok and type(state) == "table" then
			local stickKey = findKeyCode("Thumbstick1")
			local stick = stickKey ~= nil and state[stickKey] or nil
			if stick ~= nil and stick.Position ~= nil then
				xSum += finiteNumber(stick.Position.X, 0)
				ySum += finiteNumber(stick.Position.Y, 0)
			end
		end
	end
	return xSum, ySum
end

local function readGamepadButtons()
	local UserInputService = getService("UserInputService")
	if UserInputService == nil then
		return 0, 0, 0
	end
	local trim, brake, leave = 0, 0, false
	local pads = nil
	local okPads, res = pcall(function()
		return UserInputService:GetConnectedGamepads()
	end)
	if okPads and type(res) == "table" then
		pads = res
	end
	if pads == nil then
		pads = {}
		for i = 1, 4 do
			local code = findUserInputType("Gamepad" .. i)
			if code ~= nil then
				pads[#pads + 1] = code
			end
		end
	end
	local function pressed(state, name, threshold)
		local key = findKeyCode(name)
		if key == nil then
			return false
		end
		local item = state[key]
		if item == nil then
			return false
		end
		if item.Pressed == true then
			return true
		end
		if item.Position ~= nil and item.Position.Z > (threshold or 0.35) then
			return true
		end
		return false
	end
	for _, pad in ipairs(pads) do
		local ok, state = pcall(function()
			return UserInputService:GetGamepadState(pad)
		end)
		if ok and type(state) == "table" then
			local trimRight = pressed(state, "ButtonR2") or pressed(state, "ButtonR1")
			local trimLeft = pressed(state, "ButtonL2") or pressed(state, "ButtonL1")
			if trimRight and not trimLeft then
				trim += 1
			elseif trimLeft and not trimRight then
				trim -= 1
			end
			if pressed(state, "ButtonB") then
				brake = 1
			end
			if pressed(state, "ButtonX") then
				leave = true
			end
		end
	end
	return math.clamp(trim, -1, 1), brake, leave
end

function ShipInputSetup:_resolveTouchSource()
	local hud = self.Hud
	if hud ~= nil then
		if type(hud.getTouchSteer) == "function" then
			return hud.getTouchSteer, hud
		end
		if type(hud.getTouchAxis) == "function" then
			return hud.getTouchAxis, hud
		end
		if type(hud.getTouchInput) == "function" then
			return hud.getTouchInput, hud
		end
	end
	return self.TouchSteer
end

function ShipInputSetup:read()
	local s = self.State
	local tuning = self.RudderTuning
	local UserInputService = getService("UserInputService")
	local readKeys = not (self.Available == true)

	local throttle, rudder, trim, brake, leave = 0, 0, 0, 0, false

	-- Keyboard / action rudder + trim + brake + leave.
	if self.Available == true then
		rudder += (if s.rudderRight then 1 else 0) - (if s.rudderLeft then 1 else 0)
		trim += (if s.sailIncrease then 1 else 0) - (if s.sailDecrease then 1 else 0)
		if s.brake then
			brake = 1
		end
		leave = s.leaveHelm == true
		if self.AuxMotorEnabled then
			throttle += (if s.forward then 1 else 0) - (if s.reverse then 1 else 0)
		end
	elseif UserInputService ~= nil then
		local function keyDown(name)
			local code = findKeyCode(name)
			if code == nil then
				return false
			end
			local ok, down = pcall(function()
				return UserInputService:IsKeyDown(code)
			end)
			return ok and down == true
		end
		if keyDown("D") then
			rudder += 1
		end
		if keyDown("A") then
			rudder -= 1
		end
		if keyDown("E") then
			trim += 1
		end
		if keyDown("Q") then
			trim -= 1
		end
		if keyDown("Space") then
			brake = 1
		end
		if keyDown("X") then
			leave = true
		end
		if self.AuxMotorEnabled then
			if keyDown("W") then
				throttle += 1
			end
			if keyDown("S") then
				throttle -= 1
			end
		end
		local gTrim, gBrake, gLeave = readGamepadButtons()
		trim += gTrim
		if gBrake > brake then
			brake = gBrake
		end
		if gLeave then
			leave = true
		end
	end

	-- Analog gamepad left-stick X / touch steering. The server applies the
	-- locked deadzone 0.06 + exponent 1.25 exactly once (ShipSailingController),
	-- so the command payload carries the raw signed axis; shaped values are kept
	-- only for HUD/debug display to avoid double-curving analog input.
	local rawStickX, rawStickY = readGamepadStick()
	rawStickX = clamp(finiteNumber(rawStickX, 0), -1, 1)
	local stickRudder = ShipInputSetup.normalizeRudderAxis(rawStickX, tuning)
	local rawRudderTotal = rudder + rawStickX
	local shapedRudderTotal = rudder + stickRudder
	if self.AuxMotorEnabled and self.Available ~= true then
		throttle += ShipInputSetup.normalizeRudderAxis(clamp(finiteNumber(rawStickY, 0), -1, 1), tuning)
	end
	self.LastRawStickX = rawStickX

	-- Proportional centred touch steering when a touch API exists.
	local touchSource, touchOwner = self:_resolveTouchSource()
	local rawTouch, shapedTouch = 0, 0
	if touchSource ~= nil then
		local rawValue = nil
		if type(touchSource) == "function" then
			local ok, res = pcall(touchSource, touchOwner)
			if ok then
				rawValue = res
			end
		else
			local fn = touchSource.getTouchSteer or touchSource.getSteer or touchSource.getTouchAxis or touchSource.getAxis
			if type(fn) == "function" then
				local ok, res = pcall(fn, touchSource)
				if ok then
					rawValue = res
				end
			else
				rawValue = touchSource
			end
		end
		rawTouch = ShipInputSetup.resolveRawTouchSteer(rawValue)
		shapedTouch = ShipInputSetup.resolveTouchSteer(rawValue, tuning)
	end
	rawRudderTotal += rawTouch
	shapedRudderTotal += shapedTouch
	self.LastTouchRudder = shapedTouch

	-- Never write physics from here; this is only the command payload.
	local clampedRawRudder = ShipInputSetup.combineRudder(rawRudderTotal)
	self.LastRudder = ShipInputSetup.combineRudder(shapedRudderTotal)
	return {
		Throttle = if self.AuxMotorEnabled then clamp(finiteNumber(throttle, 0), -1, 1) else 0,
		Rudder = clampedRawRudder,
		SailTrim = clamp(finiteNumber(trim, 0), -1, 1),
		Brake = clamp(finiteNumber(brake, 0), 0, 1),
		LeaveHelm = leave == true,
	}
end

function ShipInputSetup:getDebugState()
	return {
		Available = self.Available == true,
		AuxMotorEnabled = self.AuxMotorEnabled == true,
		TouchBindings = self.TouchBindings or 0,
		KeyboardBindings = self.KeyboardBindings or 0,
		GamepadBindings = self.GamepadBindings or 0,
		RudderDeadzone = self.RudderTuning and self.RudderTuning.Deadzone or DEFAULT_RUDDER_DEADZONE,
		RudderCurveExponent = self.RudderTuning and self.RudderTuning.Exponent or DEFAULT_RUDDER_CURVE_EXPONENT,
		LastRawStickX = self.LastRawStickX or 0,
		LastRudder = self.LastRudder or 0,
		LastTouchRudder = self.LastTouchRudder or 0,
	}
end

function ShipInputSetup:destroy()
	for _, conn in ipairs(self.Connections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	table.clear(self.Connections)
	if self.Context ~= nil then
		pcall(function()
			self.Context:Destroy()
		end)
		self.Context = nil
	end
	self.Available = false
end

return ShipInputSetup
