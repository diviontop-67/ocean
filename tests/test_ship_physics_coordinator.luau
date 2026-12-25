-- Pure mock Lune tests for ShipPhysicsCoordinator (single shared step context).
local Coordinator = require("../src/ship/ShipPhysicsCoordinator")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end

local buoyCalls = {}
local sailCalls = {}
local buoy = { step = function(_self, dt, ctx) table.insert(buoyCalls, { dt = dt, ctx = ctx }) end }
local sail = { _step = function(_self, dt, ctx) table.insert(sailCalls, { dt = dt, ctx = ctx }) end }

local clockValue = 100
local nowValue = 5555
local connection = nil
local runService = {
	PreSimulation = {
		Connect = function(_self, fn)
			connection = { fn = fn, connected = true, Disconnect = function(self) self.connected = false end }
			return connection
		end,
	},
}
local workspace = {}

local coordinator = Coordinator.new(buoy, sail, {
	runService = runService,
	workspace = workspace,
	now = function() return nowValue end,
	clock = function() return clockValue end,
})
check(coordinator ~= nil and not coordinator:isRunning(), "coordinator starts stopped")
check(coordinator:start() == true and coordinator:isRunning(), "coordinator connects one PreSimulation")
check(connection ~= nil and connection.connected, "PreSimulation connection live")
check(coordinator:start() == true, "start is idempotent")
connection.fn(0.016)
check(#buoyCalls == 1 and #sailCalls == 1, "both controllers called once per step")
check(buoyCalls[1].ctx == sailCalls[1].ctx, "controllers receive identical context table")
check(buoyCalls[1].ctx.Now == 5555 and buoyCalls[1].ctx.FrameId == 1, "context carries raw server Now and FrameId")
check(buoyCalls[1].ctx.Dt == 0.016, "context Dt clamped/passed")
check(buoyCalls[1].dt == sailCalls[1].dt, "same dt passed to both controllers")

-- dt bounds and timestamp uniqueness
connection.fn(2.0)
check(buoyCalls[2].ctx.Dt == 0.1, "large dt clamped to 0.1")
connection.fn(-1)
check(buoyCalls[3].ctx.Dt == 0 and sailCalls[3].ctx.FrameId == 3, "negative dt clamped to 0")
check(buoyCalls[3].ctx ~= buoyCalls[2].ctx, "each step gets a fresh context table")

-- Controller errors are isolated and counted, sailing still runs.
local errCalls = 0
coordinator.Buoyancy = { step = function() error("boom") end }
coordinator.Sailing = { step = function() errCalls += 1 end }
local ctx, ok, err = coordinator:stepOnce(1 / 60)
check(not ok and type(err) == "string", "stepOnce reports controller error")
check(errCalls == 1, "sailing still steps after buoyancy error")
check(coordinator.ErrorCount == 1, "error count incremented")
check(ctx.FrameId == 4 and coordinator.LastContext == ctx, "stepOnce advances frame and records context")

-- Stop disconnects; no further calls.
coordinator.Buoyancy = buoy
coordinator.Sailing = sail
coordinator:stop()
check(not coordinator:isRunning() and not connection.connected, "stop disconnects PreSimulation")
local before = #buoyCalls
if connection.connected then
	connection.fn(0.016)
end
check(#buoyCalls == before, "disconnected callback no longer steps")

-- Nil controllers are tolerated.
local empty = Coordinator.new(nil, nil, { runService = runService, now = function() return 1 end })
local _, okEmpty = empty:stepOnce(0.016)
check(okEmpty == true and empty.FrameId == 1, "nil controllers tolerated")

print(string.format("test_ship_physics_coordinator: %d passed, %d failed", passed, failed))
if failed > 0 then error("ShipPhysicsCoordinator assertions failed") end
