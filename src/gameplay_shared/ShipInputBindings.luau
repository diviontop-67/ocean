--!strict
--[[
ShipInputBindings - client-side Input Action System binding description for the
helm controls. ShipInputSetup applies this once; ShipClient keeps keyboard /
gamepad / touch polling as a guarded fallback if InputContext is unavailable.
]]

return table.freeze({
	ContextName = "ShipContext",
	ContextPriority = 2000,
	ContextSink = true,
	BoolActions = table.freeze({
		{ Action = "HelmThrottleForward", StateKey = "forward", Keyboard = "W", Gamepad = "ButtonR2", TouchButton = "ThrottleUp" },
		{ Action = "HelmThrottleReverse", StateKey = "reverse", Keyboard = "S", Gamepad = "ButtonL2", TouchButton = "ThrottleDown" },
		{ Action = "HelmRudderLeft", StateKey = "rudderLeft", Keyboard = "A", Gamepad = "DPadLeft", TouchButton = "RudderLeft" },
		{ Action = "HelmRudderRight", StateKey = "rudderRight", Keyboard = "D", Gamepad = "DPadRight", TouchButton = "RudderRight" },
		{ Action = "HelmSailIncrease", StateKey = "sailIncrease", Keyboard = "E", Gamepad = "DPadUp", TouchButton = "TrimUp" },
		{ Action = "HelmSailDecrease", StateKey = "sailDecrease", Keyboard = "Q", Gamepad = "DPadDown", TouchButton = "TrimDown" },
		{ Action = "HelmBrake", StateKey = "brake", Keyboard = "Space", Gamepad = "ButtonB", TouchButton = "Brake" },
	}),
	CameraAction = "CameraRotate",
	CameraBindings = table.freeze({
		MouseBinding = { KeyCode = "MouseDelta", Scale = 0.01, PrimaryModifier = "MouseButton2" },
		GamepadBinding = { KeyCode = "Thumbstick2", Scale = 1.2 },
		TouchBinding = { KeyCode = "TouchDelta", Scale = 0.01 },
	}),
})
