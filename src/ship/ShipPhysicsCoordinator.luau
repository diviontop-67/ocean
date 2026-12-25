--!nonstrict
--[[
ShipPhysicsCoordinator - single server physics-step owner for the shared ship.

One RunService.PreSimulation connection creates one context per step:
  { FrameId, Now = Workspace:GetServerTimeNow() (raw shared clock), Dt,
    ProfileStartClock }
and passes the identical context to the buoyancy and sailing controllers.
Controllers run in external-step mode (no independent PreSimulation loops), so
force writes happen once, before the physics simulation step. No CFrame,
velocity or network-ownership changes live here.
]]

local ShipPhysicsCoordinator = {}
ShipPhysicsCoordinator.__index = ShipPhysicsCoordinator

local function resolveServices(opts: any)
	opts = opts or {}
	local runService = opts.runService
	local workspace = opts.workspace
	if (runService == nil or workspace == nil) and game ~= nil then
		if runService == nil then
			local ok, svc = pcall(function()
				return game:GetService("RunService")
			end)
			if ok then
				runService = svc
			end
		end
		if workspace == nil then
			local ok, svc = pcall(function()
				return game:GetService("Workspace")
			end)
			if ok then
				workspace = svc
			end
		end
	end
	return runService, workspace
end

--- opts:
---   runService, workspace (injectable for tests)
---   now: () -> number (default workspace:GetServerTimeNow; raw shared clock)
---   clock: () -> number (default os.clock; monotonic profiling only)
---   onStep: (context) -> ()
function ShipPhysicsCoordinator.new(buoyancy: any, sailing: any, opts: any?)
	opts = if type(opts) == "table" then opts else {}
	local runService, workspace = resolveServices(opts)
	local self = setmetatable({}, ShipPhysicsCoordinator)
	self.Buoyancy = buoyancy
	self.Sailing = sailing
	self.RunService = runService
	self.Workspace = workspace
	self.Clock = if type(opts.clock) == "function" then opts.clock else os.clock
	if type(opts.now) == "function" then
		self.Now = opts.now
	else
		self.Now = function(): number
			if self.Workspace == nil then
				return 0
			end
			local ok, value = pcall(function()
				return self.Workspace:GetServerTimeNow()
			end)
			if ok and type(value) == "number" and value == value then
				return value
			end
			return 0
		end
	end
	self.OnStep = if type(opts.onStep) == "function" then opts.onStep else nil
	self.FrameId = 0
	self.Connection = nil
	self.LastStepNow = 0
	self.LastStepDt = 0
	self.LastStepMs = 0
	self.StepCount = 0
	self.ErrorCount = 0
	self.LastContext = nil
	return self
end

local function runController(controller: any, dt: number, context: any): (boolean, string?)
	if controller == nil then
		return true, nil
	end
	local method = nil
	if type(controller.step) == "function" then
		method = controller.step
	elseif type(controller._step) == "function" then
		method = controller._step
	end
	if method == nil then
		return false, "NoStepMethod"
	end
	local ok, err = pcall(method, controller, dt, context)
	if not ok then
		return false, tostring(err)
	end
	return true, nil
end

--- Execute one physics step synchronously. Public so tests/QA can drive a
--- deterministic step sequence without RunService.
function ShipPhysicsCoordinator:stepOnce(dt: number?): any
	local safeDt = tonumber(dt) or 0
	if safeDt ~= safeDt or safeDt < 0 then
		safeDt = 0
	end
	safeDt = math.min(safeDt, 0.1)
	self.FrameId += 1
	self.StepCount += 1
	local profileStart = self.Clock()
	local context = {
		FrameId = self.FrameId,
		Now = self.Now(),
		Dt = safeDt,
		ProfileStartClock = profileStart,
	}
	self.LastContext = context
	self.LastStepNow = context.Now
	self.LastStepDt = context.Dt

	local okBuoy, errBuoy = runController(self.Buoyancy, context.Dt, context)
	if not okBuoy then
		self.ErrorCount += 1
		warn("[ShipPhysicsCoordinator] buoyancy step failed: " .. tostring(errBuoy))
	end
	local okSail, errSail = runController(self.Sailing, context.Dt, context)
	if not okSail then
		self.ErrorCount += 1
		warn("[ShipPhysicsCoordinator] sailing step failed: " .. tostring(errSail))
	end
	self.LastStepMs = (self.Clock() - profileStart) * 1000
	if self.OnStep ~= nil then
		pcall(self.OnStep, context, self)
	end
	return context, okBuoy and okSail, errBuoy or errSail
end

function ShipPhysicsCoordinator:start(): boolean
	if self.Connection ~= nil then
		return true
	end
	if self.RunService == nil then
		warn("[ShipPhysicsCoordinator] RunService unavailable")
		return false
	end
	self.Connection = self.RunService.PreSimulation:Connect(function(dt)
		self:stepOnce(dt)
	end)
	return true
end

function ShipPhysicsCoordinator:stop(): ()
	if self.Connection ~= nil then
		pcall(function()
			self.Connection:Disconnect()
		end)
		self.Connection = nil
	end
end

function ShipPhysicsCoordinator:destroy(): ()
	self:stop()
	self.Buoyancy = nil
	self.Sailing = nil
end

function ShipPhysicsCoordinator:isRunning(): boolean
	return self.Connection ~= nil
end

function ShipPhysicsCoordinator:getStats(): any
	return {
		FrameId = self.FrameId,
		StepCount = self.StepCount,
		ErrorCount = self.ErrorCount,
		LastStepNow = self.LastStepNow,
		LastStepDt = self.LastStepDt,
		LastStepMs = self.LastStepMs,
	}
end

return ShipPhysicsCoordinator
