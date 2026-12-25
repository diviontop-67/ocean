--!strict
--[[
ShipInputSetup - builds the Input Action System ShipContext once on the client
(ReplicatedStorage.Inputs.ShipContext) with keyboard/gamepad bindings and
best-effort touch UIButton bindings. ShipClient consumes the state cache and
falls back to its legacy polling when InputContext is unavailable.

MotorOnly actions (throttle W/S, RT/LT, touch AHEAD/ASTERN) are only created
when opts.auxMotorEnabled == true (or ShipConfig.Controls.AuxMotorEnabled).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ShipInputSetup = {}
ShipInputSetup.__index = ShipInputSetup

local function ensureFolder(parent: Instance, name: string): Folder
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

local function keyCode(name: string): Enum.KeyCode?
	local ok, res = pcall(function()
		return (Enum.KeyCode :: any)[name]
	end)
	if ok and typeof(res) == "EnumItem" then
		return res
	end
	return nil
end

local function ensureAction(parent: Instance, name: string, actionType: any): any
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

local function ensureBinding(action: any, name: string, properties: { [string]: any }): any?
	local existing = action:FindFirstChild(name)
	if existing ~= nil and existing:IsA("InputBinding") then
		existing:Destroy()
	end
	local binding = Instance.new("InputBinding")
	binding.Name = name
	local anySet = false
	for prop, value in pairs(properties) do
		local ok = pcall(function()
			(binding :: any)[prop] = value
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

--- Filter binding specs for the current motor configuration (pure, exported for tests).
function ShipInputSetup.resolveActions(bindings, auxMotorEnabled)
	local out = {}
	for _, spec in ipairs((bindings and bindings.BoolActions) or {}) do
		if spec.MotorOnly ~= true or auxMotorEnabled == true then
			out[#out + 1] = spec
		end
	end
	return out
end

local function resolveAuxMotorEnabled(opts)
	if type(opts.auxMotorEnabled) == "boolean" then
		return opts.auxMotorEnabled
	end
	local ok, config = pcall(function()
		local folder = ReplicatedStorage:FindFirstChild("ShipShared")
		local mod = folder ~= nil and folder:FindFirstChild("ShipConfig")
		if mod == nil then
			return nil
		end
		return require(mod)
	end)
	if ok and type(config) == "table" and type(config.Controls) == "table" then
		return config.Controls.AuxMotorEnabled == true
	end
	return false
end

function ShipInputSetup.new(opts: any?)
	opts = if type(opts) == "table" then opts else {}
	local self = setmetatable({}, ShipInputSetup)
	self.Available = false
	self.AuxMotorEnabled = resolveAuxMotorEnabled(opts)
	self.State = {
		forward = false,
		reverse = false,
		rudderLeft = false,
		rudderRight = false,
		sailIncrease = false,
		sailDecrease = false,
		brake = false,
	}
	self.Connections = {}
	self.Context = nil
	self.Actions = {}
	self.TouchBindings = 0
	self.CameraAction = nil
	if RunService:IsServer() then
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
	local okShared, sharedResult = pcall(function()
		local folder = ReplicatedStorage:FindFirstChild("GameplayShared")
		return folder ~= nil and require(folder:FindFirstChild("ShipInputBindings"))
	end)
	if okShared and type(sharedResult) == "table" then
		bindingsModule = sharedResult
	end
	if bindingsModule == nil then
		-- Local default matching ShipInputBindings.
		bindingsModule = {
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
			CameraBindings = {
				MouseBinding = { KeyCode = "MouseDelta", Scale = 0.01, PrimaryModifier = "MouseButton2" },
				GamepadBinding = { KeyCode = "Thumbstick2", Scale = 1.2 },
				TouchBinding = { KeyCode = "TouchDelta", Scale = 0.01 },
			},
		}
	end

	local inputs = ensureFolder(ReplicatedStorage, "Inputs")
	local existingCtx = inputs:FindFirstChild(bindingsModule.ContextName or "ShipContext")
	if existingCtx ~= nil then
		existingCtx:Destroy()
	end
	local context = Instance.new("InputContext")
	context.Name = bindingsModule.ContextName or "ShipContext"
	pcall(function()
		(context :: any).Priority = bindingsModule.ContextPriority or 2000
		(context :: any).Sink = bindingsModule.ContextSink ~= false
	end)
	context.Enabled = false
	context.Parent = inputs
	self.Context = context

	local playerGui = Players.LocalPlayer and Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local function findTouchButton(name: string): GuiButton?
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

	for _, spec in ipairs(ShipInputSetup.resolveActions(bindingsModule, self.AuxMotorEnabled)) do
		local action = ensureAction(context, spec.Action, (Enum :: any).InputActionType.Bool)
		if action ~= nil then
			local kb = keyCode(spec.Keyboard)
			if kb ~= nil then
				ensureBinding(action, "Keyboard", { KeyCode = kb })
			end
			local gp = keyCode(spec.Gamepad)
			if gp ~= nil then
				ensureBinding(action, "Gamepad", { KeyCode = gp })
			end
			local touchButton = findTouchButton(spec.TouchButton)
			if touchButton ~= nil then
				local bound = ensureBinding(action, "Touch", { UIButton = touchButton })
				if bound ~= nil then
					self.TouchBindings += 1
				end
			end
			self.Actions[spec.Action] = action
			local stateKey = spec.StateKey
			local conn = action.StateChanged:Connect(function(value)
				self.State[stateKey] = value == true
			end)
			table.insert(self.Connections, conn)
		end
	end

	local camAction = ensureAction(context, bindingsModule.CameraAction or "CameraRotate", (Enum :: any).InputActionType.Direction2D)
	if camAction ~= nil then
		for bindingName, props in pairs(bindingsModule.CameraBindings or {}) do
			local code = keyCode(props.KeyCode)
			if code ~= nil then
				local copy = {}
				for k, v in pairs(props) do
					if k == "KeyCode" then
						copy[k] = code
					elseif k == "PrimaryModifier" and type(v) == "string" then
						local mod = keyCode(v)
						if mod ~= nil then
							copy[k] = mod
						end
					else
						copy[k] = v
					end
				end
				ensureBinding(camAction, bindingName, copy)
			end
		end
		self.CameraAction = camAction
	end

	self.Available = self.Context ~= nil and #self.Connections > 0
	return self
end

function ShipInputSetup:setEnabled(enabled: boolean): ()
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
	end
end

function ShipInputSetup:read()
	local s = self.State
	local throttle = 0
	if self.AuxMotorEnabled then
		throttle = math.clamp((if s.forward then 1 else 0) - (if s.reverse then 1 else 0), -1, 1)
	end
	return {
		Throttle = throttle,
		Rudder = math.clamp((if s.rudderRight then 1 else 0) - (if s.rudderLeft then 1 else 0), -1, 1),
		SailTrim = math.clamp((if s.sailIncrease then 1 else 0) - (if s.sailDecrease then 1 else 0), -1, 1),
		Brake = if s.brake then 1 else 0,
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
