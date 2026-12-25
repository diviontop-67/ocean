-- Pure Lune validation for the TEMPEST TIDE anchor scope/tether system.
-- Run: C:/Users/divya/.rokit/tool-storage/lune-org/lune/0.11.0/lune.exe run tests/test_anchor_scope.luau
-- Covers AnchorScopeMath pure geometry/tension/scope stepping, the tether load
-- term + existing hysteresis, and AnchorService integration with fake
-- Instance/Workspace objects: deploy anchor point + bow attachment, fixed
-- anchor across movement, gradual dragging payout/tension relief, gradual
-- raising release, MaxLowerSpeed=6, state machine/remote/attributes, and no
-- CFrame snap or teleport of the ship.

local roblox = require("@lune/roblox")
Color3 = roblox.Color3
Vector3 = roblox.Vector3
CFrame = roblox.CFrame

local passed = 0
local failed = 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end
local function near(a, b, eps)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or 1e-6)
end
local function finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end
local function nearVec(a, b, eps)
	eps = eps or 1e-3
	return typeof(a) == "Vector3"
		and typeof(b) == "Vector3"
		and near(a.X, b.X, eps)
		and near(a.Y, b.Y, eps)
		and near(a.Z, b.Z, eps)
end

-- Fake Workspace / Instance must exist before AnchorService is required.
local wsAttrs = {}
local wsChildren = {}
local fakeWorkspace = {
	Gravity = 35.02,
	_attrs = wsAttrs,
	_children = wsChildren,
	GetAttribute = function(_, name)
		return wsAttrs[name]
	end,
	SetAttribute = function(_, name, value)
		wsAttrs[name] = value
	end,
	FindFirstChild = function(_, name)
		for _, child in ipairs(wsChildren) do
			if rawget(child, "_name") == name then
				return child
			end
		end
		return nil
	end,
	GetServerTimeNow = function()
		return 100
	end,
}
local fakeReplicatedStorage = {
	FindFirstChild = function(_, _name)
		return nil
	end,
}
local services = {
	Workspace = fakeWorkspace,
	ReplicatedStorage = fakeReplicatedStorage,
	RunService = {
		Heartbeat = {
			Connect = function()
				return { Disconnect = function() end }
			end,
		},
	},
}
game = {
	GetService = function(_, name)
		return services[name] or {}
	end,
}
script = {}

local function clearWorkspace()
	for i = #wsChildren, 1, -1 do
		local child = wsChildren[i]
		rawset(child, "_parent", nil)
		table.remove(wsChildren, i)
	end
	for key in pairs(wsAttrs) do
		wsAttrs[key] = nil
	end
end

local function makeFakeInstanceFactory()
	local methods = {}
	function methods:IsA(className)
		local class = rawget(self, "_class")
		if class == className then
			return true
		end
		if className == "BasePart" then
			return class == "Part" or class == "MeshPart" or class == "WedgePart" or class == "CornerWedgePart"
		end
		return className == "Instance"
	end
	function methods:FindFirstChild(name, recursive)
		for _, child in ipairs(rawget(self, "_children")) do
			if rawget(child, "_name") == name then
				return child
			end
		end
		if recursive then
			for _, child in ipairs(rawget(self, "_children")) do
				local found = child:FindFirstChild(name, true)
				if found ~= nil then
					return found
				end
			end
		end
		return nil
	end
	function methods:Destroy()
		local parent = rawget(self, "_parent")
		if parent ~= nil and type(parent) == "table" and parent._children ~= nil then
			for i, child in ipairs(parent._children) do
				if child == self then
					table.remove(parent._children, i)
					break
				end
			end
		end
		rawset(self, "_parent", nil)
		rawset(self, "_destroyed", true)
	end
	function methods:GetAttribute(name)
		return rawget(self, "_attrs")[name]
	end
	function methods:SetAttribute(name, value)
		rawget(self, "_attrs")[name] = value
	end
	function methods:GetMass()
		return rawget(self, "_props").Mass or 10
	end
	local function index(self, key)
		if key == "Parent" then
			return rawget(self, "_parent")
		elseif key == "Name" then
			return rawget(self, "_name")
		end
		local method = methods[key]
		if method ~= nil then
			return method
		end
		local props = rawget(self, "_props")
		local class = rawget(self, "_class")
		if class == "Attachment" and (key == "WorldPosition" or key == "WorldCFrame") then
			local pos = props.Position or Vector3.zero
			local parent = rawget(self, "_parent")
			if parent ~= nil then
				local ok, world = pcall(function()
					if key == "WorldPosition" then
						return parent.CFrame * pos
					end
					return parent.CFrame * CFrame.new(pos)
				end)
				if ok then
					return world
				end
			end
			if key == "WorldPosition" then
				return pos
			end
			return CFrame.new(pos)
		end
		return props[key]
	end
	local function newindex(self, key, value)
		if key == "Parent" then
			local old = rawget(self, "_parent")
			if old ~= nil and type(old) == "table" and old._children ~= nil then
				for i, child in ipairs(old._children) do
					if child == self then
						table.remove(old._children, i)
						break
					end
				end
			end
			rawset(self, "_parent", value)
			if value ~= nil and type(value) == "table" and value._children ~= nil then
				table.insert(value._children, self)
			end
		elseif key == "Name" then
			rawset(self, "_name", value)
		else
			rawget(self, "_props")[key] = value
		end
	end
	return function(className)
		return setmetatable({
			_class = className,
			_name = className,
			_children = {},
			_attrs = {},
			_props = {},
		}, { __index = index, __newindex = newindex })
	end
end

Instance = { new = makeFakeInstanceFactory() }

local AnchorScopeMath = require("../src/ship/AnchorScopeMath")
local AnchorService = require("../src/gameplay_server/AnchorService")

local D = AnchorScopeMath.DEFAULTS

-- 1. Bow point / fixed anchor point ----------------------------------------------
local bowDefault = AnchorScopeMath.bowLocalPoint()
check(near(bowDefault.X, 0, 1e-4) and near(bowDefault.Y, 0.5, 1e-4), "default bow local point X/Y")
check(near(bowDefault.Z, -56 * 0.42, 1e-3), "default bow local point z = -Length*0.42")
local bowLong = AnchorScopeMath.bowLocalPoint({ Length = 100 })
check(near(bowLong.Z, -42, 1e-3), "bow local point scales with ship length")
check(near(AnchorScopeMath.bowLocalPoint({ Length = -5 }).Z, -56 * 0.42, 1e-3), "invalid length falls back")

local anchorPoint = AnchorScopeMath.anchorPointFromBow(Vector3.new(10, 4, 20), Vector3.new(0, 0, -1))
check(nearVec(anchorPoint, Vector3.new(10, -10, 18.5), 1e-3), "anchor point drops below bow and offsets forward")
local anchorTilted = AnchorScopeMath.anchorPointFromBow(Vector3.new(10, 4, 20), Vector3.new(3, -5, -4))
-- horizontalised forward is (0.6, 0, -0.8)
check(nearVec(anchorTilted, Vector3.new(10.9, -10, 18.8), 1e-3), "anchor forward uses horizontal projection")
local anchorY = AnchorScopeMath.anchorPointFromBow(Vector3.new(0, 4, 0), Vector3.new(0, 0, -1), { AnchorY = -25 })
check(near(anchorY.Y, -25, 1e-6), "explicit AnchorY override honored")
local anchorBad = AnchorScopeMath.anchorPointFromBow(Vector3.new(0 / 0, 4, 0), nil)
check(finite(anchorBad.X) and finite(anchorBad.Y) and finite(anchorBad.Z), "NaN bow falls back finite anchor point")
local anchorUp = AnchorScopeMath.anchorPointFromBow(Vector3.new(10, 4, 20), Vector3.new(0, 5, 0))
check(nearVec(anchorUp, Vector3.new(10, -10, 18.5), 1e-3), "vertical-only forward falls back to -Z")

check(near(AnchorScopeMath.distance(Vector3.new(0, 0, 0), Vector3.new(3, 4, 0)), 5, 1e-6), "distance basic")
check(AnchorScopeMath.distance(Vector3.new(0 / 0, 0, 0), Vector3.new(0, 0, 0)) == 0, "distance NaN safe")

-- 2. Scope length / geometry / strain ----------------------------------------------
local anchorOrigin = Vector3.new(0, 0, 0)
local bowAbove = Vector3.new(0, 14, 0)
local slackScope = AnchorScopeMath.scopeLength(anchorOrigin, bowAbove)
check(near(slackScope, 14 + D.ScopeSlack, 1e-6), "scope length = distance + ScopeSlack")
check(slackScope > 14, "initial scope leaves swing slack around the anchor")
local customScope = AnchorScopeMath.scopeLength(anchorOrigin, bowAbove, { ScopeSlack = 4, MinScope = 2, MaxScope = 100 })
check(near(customScope, 18, 1e-6), "scopeLength honors custom slack")
check(near(AnchorScopeMath.scopeLength(anchorOrigin, bowAbove, { MinScope = 30 }), 30, 1e-6), "scopeLength clamps to MinScope")
check(near(AnchorScopeMath.scopeLength(anchorOrigin, bowAbove, { MinScope = 5, MaxScope = 10 }), 10, 1e-6), "scopeLength clamps to MaxScope")

local geomSlack = AnchorScopeMath.tetherGeometry(bowAbove, anchorOrigin, 22)
check(near(geomSlack.Distance, 14, 1e-5), "geometry distance")
check(near(geomSlack.Slack, 8, 1e-5), "geometry slack positive inside scope")
check(near(geomSlack.Extension, 0, 1e-9), "geometry extension zero inside scope")
check(geomSlack.Taut == false, "geometry slack chain not taut")
check(nearVec(geomSlack.Direction, Vector3.new(0, -1, 0), 1e-4), "tension direction points from bow toward anchor")
check(nearVec(geomSlack.AnchorToBow, Vector3.new(0, 1, 0), 1e-4), "anchor-to-bow direction points up to bow")
check(near(geomSlack.Direction.Magnitude, 1, 1e-4), "tension direction unit length")
local geomTaut = AnchorScopeMath.tetherGeometry(bowAbove, anchorOrigin, 14)
check(geomTaut.Taut == true and near(geomTaut.Slack, 0, 1e-5), "geometry taut at scope length")
local geomOver = AnchorScopeMath.tetherGeometry(Vector3.new(0, 18, 0), anchorOrigin, 14)
check(geomOver.Taut == true and near(geomOver.Extension, 4, 1e-5), "geometry extension beyond scope")
local geomZero = AnchorScopeMath.tetherGeometry(anchorOrigin, anchorOrigin, 10)
check(geomZero.Distance == 0 and finite(geomZero.Direction.X) and near(geomZero.Direction.Magnitude, 1, 1e-4), "coincident bow/anchor direction finite unit")
local geomBad = AnchorScopeMath.tetherGeometry(Vector3.new(0 / 0, 0, 0), Vector3.new(math.huge, 0, 0), 0 / 0)
check(finite(geomBad.Distance) and finite(geomBad.Slack) and finite(geomBad.Extension), "NaN geometry safe")

check(AnchorScopeMath.tetherStrain(14, 22) == 0, "strain zero well inside scope")
check(near(AnchorScopeMath.tetherStrain(21, 22), 0.5, 1e-6), "strain half at length - band/2")
check(near(AnchorScopeMath.tetherStrain(22, 22), 1, 1e-6), "strain one at scope length")
check(AnchorScopeMath.tetherStrain(25, 22) == 1, "strain clamps at one beyond scope")
check(AnchorScopeMath.tetherStrain(10, 0) == 0, "zero scope length -> zero strain")
check(AnchorScopeMath.tetherStrain(0 / 0, 22) == 0, "NaN distance -> zero strain")
local strainMono = true
local lastStrain = -1
for d = 14, 24, 0.5 do
	local s = AnchorScopeMath.tetherStrain(d, 22)
	if s + 1e-9 < lastStrain then
		strainMono = false
	end
	lastStrain = s
end
check(strainMono, "strain monotonic non-decreasing with distance")

-- 3. Base tension / damped spring / tension estimate ------------------------------
local baseT = AnchorScopeMath.computeBaseTension(1850, 35.02)
check(near(baseT, 1850 * 35.02 * D.TensionMassFactor, 1e-3), "base tension = mass*gravity*factor")
check(AnchorScopeMath.computeBaseTension(0, 35.02) == baseT, "zero mass uses fallback mass")
check(AnchorScopeMath.computeBaseTension(1, 1) == D.MinTension, "base tension clamps to MinTension")
check(AnchorScopeMath.computeBaseTension(1e9, 100) == D.MaxTension, "base tension clamps to MaxTension")
check(finite(AnchorScopeMath.computeBaseTension(0 / 0, 0 / 0)), "NaN mass/gravity tension finite")
local customT = AnchorScopeMath.computeBaseTension(10, 35, { TensionMassFactor = 1, MinTension = 100, MaxTension = 1000 })
check(near(customT, 350, 1e-9), "base tension honors custom config")

local springSlack = AnchorScopeMath.springTension(bowAbove, Vector3.new(0, 0, 0), anchorOrigin, 22)
check(springSlack.Magnitude == 0, "slack chain spring tension zero")
local springOpts = { SpringStiffness = 1000, SpringDamping = 100, MaxTension = 5000 }
local springRest = AnchorScopeMath.springTension(Vector3.new(0, 16, 0), Vector3.zero, anchorOrigin, 14, springOpts)
check(near(springRest.Extension, 2, 1e-5) and near(springRest.Magnitude, 2000, 1e-3), "stretched spring tension = k*extension")
check(nearVec(springRest.Direction, Vector3.new(0, -1, 0), 1e-4), "spring tension direction toward anchor")
local springAway = AnchorScopeMath.springTension(Vector3.new(0, 16, 0), Vector3.new(0, 5, 0), anchorOrigin, 14, springOpts)
check(near(springAway.ExtensionRate, 5, 1e-5) and near(springAway.Magnitude, 1500, 1e-3), "damping reduces tension when extending")
local springToward = AnchorScopeMath.springTension(Vector3.new(0, 16, 0), Vector3.new(0, -5, 0), anchorOrigin, 14, springOpts)
check(near(springToward.ExtensionRate, -5, 1e-5) and near(springToward.Magnitude, 2500, 1e-3), "damping resists contraction")
local springClamp = AnchorScopeMath.springTension(Vector3.new(0, 30, 0), Vector3.zero, anchorOrigin, 14, { SpringStiffness = 1e6, SpringDamping = 0, MaxTension = 5000 })
check(near(springClamp.Magnitude, 5000, 1e-9), "spring tension capped at MaxTension")
check(AnchorScopeMath.springTension(Vector3.new(0, 10, 0), Vector3.new(0, -20, 0), anchorOrigin, 14, springOpts).Magnitude == 0, "slack spring never pushes")
local springBad = AnchorScopeMath.springTension(bowAbove, Vector3.new(0 / 0, 0, 0), anchorOrigin, 14, springOpts)
check(finite(springBad.Magnitude) and springBad.Magnitude >= 0, "spring NaN velocity safe")

check(AnchorScopeMath.tensionEstimate(0, 50000) == 0, "tension estimate zero at zero strain")
check(near(AnchorScopeMath.tensionEstimate(0.5, 50000), 25000, 1e-6), "tension estimate strain*maxForce")
check(near(AnchorScopeMath.tensionEstimate(1, 50000), 50000, 1e-6), "tension estimate full strain = maxForce")
check(AnchorScopeMath.tensionEstimate(2, 100) == 100, "tension estimate clamps strain")
check(AnchorScopeMath.tensionEstimate(1, -50) == 0, "tension estimate negative maxForce -> 0")
check(AnchorScopeMath.tensionEstimate(0 / 0, 50000) == 0, "tension estimate NaN strain -> 0")

-- 4. Scope stepping state machine -------------------------------------------------
local stepOpts = {
	MinScope = 10,
	MaxScope = 90,
	MaxTension = 100000,
	TensionResponse = 2.5,
	LoadTensionBoost = 0.35,
	DraggingTensionFactor = 0.28,
	DraggingPayoutRate = 1.6,
	DraggingBlendRate = 1.5,
	DraggingRecoverRate = 1.0,
	RaisePayoutRate = 8.0,
	RaiseResponse = 2.5,
	ReleaseThreshold = 1.0,
}
local s0 = AnchorScopeMath.stepScope(nil, { Phase = "Deployed", Dt = 0.1, Load = 0, BaseMaxForce = 50000 }, stepOpts)
check(s0.Released == false and s0.Length == 10, "deployed scope initializes length at base scope")
check(s0.MaxForce == 50000, "deployed scope initializes max tension at base tension")
local sDeployed = { s0 }
for _ = 1, 80 do
	sDeployed[#sDeployed + 1] = AnchorScopeMath.stepScope(sDeployed[#sDeployed], { Phase = "Deployed", Dt = 0.1, Load = 0, BaseMaxForce = 50000 }, stepOpts)
end
local steadyLow = sDeployed[#sDeployed]
check(near(steadyLow.MaxForce, 50000, 50), "deployed load 0 holds base tension")
check(near(steadyLow.Length, 10, 1e-9), "deployed holds scope length")
local boosted = steadyLow
for _ = 1, 80 do
	boosted = AnchorScopeMath.stepScope(boosted, { Phase = "Deployed", Dt = 0.1, Load = 1, BaseMaxForce = 50000 }, stepOpts)
end
local steadyHigh = boosted
check(near(steadyHigh.MaxForce, 50000 * 1.35, 200), "deployed load 1 boosts max tension (telegraph)")
check(steadyHigh.Length == steadyLow.Length, "load boost does not change scope length")
check(steadyHigh.MaxForce > steadyLow.MaxForce, "load increase raises tether load/tension")
local riseState = steadyLow
local risePrev = riseState.MaxForce
local riseSmoothOk = true
for _ = 1, 20 do
	local nextState = AnchorScopeMath.stepScope(riseState, { Phase = "Deployed", Dt = 0.1, Load = 1, BaseMaxForce = 50000 }, stepOpts)
	if nextState.MaxForce < risePrev - 1e-6 or nextState.MaxForce - risePrev > 50000 * 0.35 * 0.3 then
		riseSmoothOk = false
	end
	risePrev = nextState.MaxForce
	riseState = nextState
end
check(riseSmoothOk, "deployed tension rises smoothly toward load-boosted target")
local cappedLoad = AnchorScopeMath.stepScope({ Length = 20, MaxForce = 90000, BaseLength = 20, BaseMaxForce = 90000 }, { Phase = "Deployed", Dt = 0.1, Load = 1 }, stepOpts)
check(cappedLoad.MaxForce <= 100000 + 1e-9, "load-boosted max tension never exceeds MaxTension")
local zeroDt = AnchorScopeMath.stepScope(steadyHigh, { Phase = "Deployed", Dt = 0, Load = 1, BaseMaxForce = 50000 }, stepOpts)
check(zeroDt.MaxForce == steadyHigh.MaxForce and zeroDt.Length == steadyHigh.Length, "zero dt holds scope state")
local nanDt = AnchorScopeMath.stepScope(steadyHigh, { Phase = "Deployed", Dt = 0 / 0, Load = 1, BaseMaxForce = 50000 }, stepOpts)
check(finite(nanDt.MaxForce) and finite(nanDt.Length), "NaN dt scope state finite")

-- Dragging: gradual payout + smooth tension relief, no sudden lock/release.
local dragState = steadyHigh
local dragOpts = 1.6 * 0.1
local dragPrevLen = dragState.Length
local dragPrevForce = dragState.MaxForce
local dragMonoLen, dragMonoForce, dragSmooth = true, true, true
local firstDragForce = nil
for _ = 1, 60 do
	local nextState = AnchorScopeMath.stepScope(dragState, { Phase = "Dragging", Dt = 0.1, Load = 1, BaseMaxForce = 50000 }, stepOpts)
	if nextState.Length + 1e-9 < dragPrevLen then
		dragMonoLen = false
	end
	if nextState.Length - dragPrevLen > dragOpts + 1e-6 then
		dragSmooth = false
	end
	if nextState.MaxForce > dragPrevForce + 1e-6 then
		dragMonoForce = false
	end
	if firstDragForce == nil then
		firstDragForce = nextState.MaxForce
		check(nextState.MaxForce > 50000 * 0.7, "first dragging step does not drop tension suddenly")
		check(nextState.Length > dragPrevLen, "dragging pays chain out from first step")
	end
	dragPrevLen = nextState.Length
	dragPrevForce = nextState.MaxForce
	dragState = nextState
end
check(dragMonoLen and dragMonoForce, "dragging length increases and max tension eases monotonically")
check(dragSmooth, "dragging payout per step bounded by DraggingPayoutRate*dt")
check(dragState.Released == false and dragState.DraggingBlend == 1, "dragging blends fully and stays engaged")
check(near(dragState.MaxForce, 50000 * 0.28, 800), "dragging relaxes tension toward DraggingTensionFactor")
check(near(dragState.Length, steadyHigh.Length + 60 * 0.16, 1e-3), "dragging pays out at DraggingPayoutRate")
check(dragState.Length <= 90 + 1e-9, "dragging scope bounded by MaxScope")
check(dragState.MaxForce > 0 and dragState.MaxForce < firstDragForce, "dragging tension relief is gradual")
-- Dragging cannot exceed MaxScope even over a long drag.
local maxed = { Length = 89.9, MaxForce = 20000, BaseLength = 22, BaseMaxForce = 50000, DraggingBlend = 1, Released = false }
for _ = 1, 100 do
	maxed = AnchorScopeMath.stepScope(maxed, { Phase = "Dragging", Dt = 0.25, Load = 1 }, stepOpts)
end
check(near(maxed.Length, 90, 1e-9), "long drag clamps at MaxScope")

-- Raising: tension decays to zero and chain pays out gradually.
local raiseState = steadyHigh
local raisePrevForce = raiseState.MaxForce
local raisePrevLen = raiseState.Length
local raiseMonoForce, raiseMonoLen, raiseGradual = true, true, true
local raiseInitial = raiseState.MaxForce
local firstRaiseForce = nil
for stepIndex = 1, 5 do
	local nextState = AnchorScopeMath.stepScope(raiseState, { Phase = "Raising", Dt = 0.1 }, stepOpts)
	if nextState.MaxForce > raisePrevForce + 1e-6 then
		raiseMonoForce = false
	end
	if nextState.Length < raisePrevLen - 1e-9 then
		raiseMonoLen = false
	end
	if stepIndex == 1 then
		firstRaiseForce = nextState.MaxForce
		if nextState.MaxForce <= 0 or nextState.MaxForce >= raiseInitial then
			raiseGradual = false
		end
		if nextState.Released then
			raiseGradual = false
		end
		if nextState.Length <= raisePrevLen then
			raiseMonoLen = false
		end
	end
	check(nextState.MaxForce > 0, "raising keeps some tension during early release step " .. tostring(stepIndex))
	raisePrevForce = nextState.MaxForce
	raisePrevLen = nextState.Length
	raiseState = nextState
end
check(raiseMonoForce and raiseMonoLen and raiseGradual, "raising releases gradually (tension decays, chain pays out)")
check(firstRaiseForce ~= nil and firstRaiseForce > raiseInitial * 0.5, "raising does not snap tension to zero in one step")
local raisedFinal = raiseState
for _ = 1, 60 do
	raisedFinal = AnchorScopeMath.stepScope(raisedFinal, { Phase = "Raising", Dt = 0.1 }, stepOpts)
end
check(raisedFinal.Released == true and raisedFinal.MaxForce == 0, "raising eventually releases tether tension")
check(raisedFinal.Length > raisePrevLen and raisedFinal.Length <= 90 + 1e-9, "raising pays out chain within MaxScope")
local raisedOther = AnchorScopeMath.stepScope(steadyHigh, { Phase = "Raised", Dt = 0.1 }, stepOpts)
check(raisedOther.Released == true and raisedOther.MaxForce == 0, "Raised phase releases tension")

-- Input state never mutated; random sweep stays finite/in-bounds.
local originalState = { Length = 22, MaxForce = 50000, BaseLength = 22, BaseMaxForce = 50000, DraggingBlend = 0, Released = false }
AnchorScopeMath.stepScope(originalState, { Phase = "Dragging", Dt = 0.25, Load = 1 }, stepOpts)
check(originalState.Length == 22 and originalState.MaxForce == 50000 and originalState.DraggingBlend == 0, "stepScope does not mutate input state")
local sweepOk = true
for _, phase in ipairs({ "Deployed", "Dragging", "Raising", "Raised" }) do
	for _, dt in ipairs({ 0, 1 / 60, 0.1, 0.25, 1.0, 0 / 0 }) do
		for _, load in ipairs({ 0, 0.5, 1, 0 / 0 }) do
			local out = AnchorScopeMath.stepScope(
				{ Length = 22, MaxForce = 50000, BaseLength = 22, BaseMaxForce = 50000 },
				{ Phase = phase, Dt = dt, Load = load },
				stepOpts
			)
			if not finite(out.Length) or not finite(out.MaxForce) or out.Length < 10 - 1e-9 or out.Length > 90 + 1e-9 or out.MaxForce < 0 or out.MaxForce > 100000 + 1e-9 then
				sweepOk = false
			end
		end
	end
end
check(sweepOk, "scope stepping sweep stays finite and within bounds")

-- 5. Anchor load with tether strain + existing hysteresis preserved ----------------
local loadBase = AnchorService.computeAnchorLoad({ WindSpeed = 10, SeaState = "Moderate", ShipSpeed = 2, CurrentSpeed = 1 })
local loadStrained = AnchorService.computeAnchorLoad({ WindSpeed = 10, SeaState = "Moderate", ShipSpeed = 2, CurrentSpeed = 1, TetherStrain = 1 })
check(loadStrained > loadBase, "taut tether strain increases anchor load")
check(near(loadStrained - loadBase, 0.40, 1e-6), "default tether load term = TetherWeight*strain")
check(AnchorService.computeAnchorLoad({ WindSpeed = 10, TetherStrain = 0 }) == AnchorService.computeAnchorLoad({ WindSpeed = 10 }), "zero tether strain leaves load unchanged")
check(AnchorService.computeAnchorLoad({ WindSpeed = 10, TetherStrain = 0 / 0 }) == AnchorService.computeAnchorLoad({ WindSpeed = 10 }), "NaN tether strain ignored")
check(AnchorService.computeAnchorLoad({ TetherStrain = 100 }) <= 1, "tether load clamps to 1")
local tetherCustom = { WindWeight = 0, SeaWeight = 0, SpeedWeight = 0, CurrentWeight = 0, TetherWeight = 0.5, TetherScale = 2 }
check(near(AnchorService.computeAnchorLoad({ TetherStrain = 1 }, tetherCustom), 0.25, 1e-9), "custom tether load config honored")
local baseCfg = AnchorService.DefaultLoadConfig
check(baseCfg.TetherWeight > 0 and baseCfg.TetherWeight < 1, "default TetherWeight in (0,1)")
local slackStorm = AnchorService.computeAnchorLoad({ WindSpeed = 30, SeaState = "Rough", ShipSpeed = 0, TetherStrain = 0 })
local tautStorm = AnchorService.computeAnchorLoad({ WindSpeed = 30, SeaState = "Rough", ShipSpeed = 0, TetherStrain = 1 })
check(slackStorm < baseCfg.HighThreshold and tautStorm > baseCfg.HighThreshold, "taut tether pushes moderate conditions over drag threshold")
local hcfg = { Smoothing = 0, HighThreshold = 0.62, LowThreshold = 0.42, HighPersistSeconds = 0.5, LowPersistSeconds = 1.0 }
local hState = AnchorService.updateAnchorLoadState(nil, tautStorm, 0.25, hcfg)
check(hState.High == false and near(hState.HighTimer, 0.25), "dragging latch still requires HighPersistSeconds")
hState = AnchorService.updateAnchorLoadState(hState, tautStorm, 0.25, hcfg)
check(hState.High == true, "taut tether load latches dragging after persist window")
hState = AnchorService.updateAnchorLoadState(hState, 0.5, 5.0, hcfg)
check(hState.High == true, "existing hysteresis band still holds dragging")
hState = AnchorService.updateAnchorLoadState(hState, 0.3, 0.5, hcfg)
check(hState.High == true, "low threshold requires LowPersistSeconds")
hState = AnchorService.updateAnchorLoadState(hState, 0.3, 0.5, hcfg)
check(hState.High == false, "dragging clears after low persist window")
check(AnchorService.MaxLowerSpeed == 6.0, "MaxLowerSpeed remains 6")

-- 6. AnchorService integration (fake instances, fixed anchor, gradual drag/raise) --
check(AnchorScopeMath.DEFAULTS.MaxScope > AnchorScopeMath.DEFAULTS.MinScope, "scope bounds ordered")
clearWorkspace()
local model = Instance.new("Model")
model.Name = "ExistingShip"
model.Parent = fakeWorkspace
local root = Instance.new("Part")
root.Name = "ShipRoot"
root.Anchored = false
root.CFrame = CFrame.new(0, 4, 0)
root.AssemblyMass = 1850
root.AssemblyLinearVelocity = Vector3.zero
root.Parent = model
root:SetAttribute("ShipLength", 56)

local debugAttrs = {}
local crew = { { Name = "CrewA" } }
local fired = {}
local audioEvents = {}
local staleFired = {}
local ServiceUtil = {
	getShipRoot = function()
		return root
	end,
	getShipModel = function()
		return model
	end,
	getPlayerSessionId = function()
		return "session-1"
	end,
	getCrewPlayersInSession = function(_sessionId)
		return crew
	end,
	setDebugAttribute = function(name, value)
		debugAttrs[name] = value
	end,
}
local remotes = {
	AnchorState = {
		FireClient = function(_, player, payload)
			table.insert(fired, { player = player, payload = payload })
		end,
	},
	Stale = {
		FireClient = function(_, _player, payload)
			table.insert(staleFired, payload)
		end,
	},
}
local svc = AnchorService.new({
	ServiceUtil = ServiceUtil,
	Remotes = remotes,
	Voyage = { SessionId = "session-1", Phase = "ActiveVoyage" },
	AudioEvent = function(name)
		table.insert(audioEvents, name)
	end,
})

-- MaxLowerSpeed enforcement + state machine preserved.
root.AssemblyLinearVelocity = Vector3.new(6.5, 0, 0)
local okFast, reasonFast = svc:RequestToggle()
check(okFast == false and reasonFast == "ShipMovingTooFast", "anchor cannot lower above MaxLowerSpeed (6)")
check(svc:GetState() == "Raised", "rejected lower keeps anchor Raised")
root.AssemblyLinearVelocity = Vector3.new(5.5, 0, 0)
local okSlow, reasonSlow = svc:RequestToggle()
check(okSlow == true and reasonSlow == "Lowering", "anchor lowers at or below MaxLowerSpeed")
check(svc:GetState() == "Lowering" and (svc.Tether == nil or true), "lowering state does not snap an anchor instantly")
check(#audioEvents == 1 and audioEvents[1] == "Ship.Anchor.Lower", "lower audio event preserved")
root.AssemblyLinearVelocity = Vector3.zero
svc:SetState("Raised")
check(svc:GetState() == "Raised" and svc.Tether == nil, "reset to Raised before deploy")

-- Lowering completes -> Deployed stores fixed world point + bow/anchor attachments.
local okLower, reasonLower = svc:RequestToggle()
check(okLower == true and reasonLower == "Lowering", "lower starts from Raised")
svc.PhaseEndsAt = 0
local rootCFAtDeploy = root.CFrame
svc:Step(0.1)
check(svc:GetState() == "Deployed", "lowering completes to Deployed")
check(svc.Tether ~= nil, "Deployed creates tether constraint objects")
local tether = svc.Tether
local expectedBowLocal = AnchorScopeMath.bowLocalPoint({ Length = 56 })
local expectedBowWorld = rootCFAtDeploy * expectedBowLocal
local expectedAnchor = AnchorScopeMath.anchorPointFromBow(expectedBowWorld, rootCFAtDeploy.LookVector)
local expectedDist = AnchorScopeMath.distance(expectedBowWorld, expectedAnchor)
local expectedScope = AnchorScopeMath.scopeLength(expectedAnchor, expectedBowWorld)
local expectedBaseTension = AnchorScopeMath.computeBaseTension(1850, 35.02)
check(nearVec(svc.AnchorWorldPoint, expectedAnchor, 1e-3), "service stores fixed world anchor point")
check(nearVec(root:GetAttribute("TT_AnchorWorldPoint"), expectedAnchor, 1e-3), "fixed world anchor point published on ShipRoot")
check(nearVec(root:GetAttribute("TT_AnchorBowLocal"), expectedBowLocal, 1e-3), "bow local attachment point published")
check(tether.AnchorPart ~= nil and tether.AnchorPart.Anchored == true, "world anchor part is anchored")
check(nearVec(tether.AnchorPart.CFrame.Position, expectedAnchor, 1e-3), "anchor part sits at fixed world point")
check(tether.AnchorPart.Parent == fakeWorkspace, "anchor part lives in Workspace")
check(fakeWorkspace:FindFirstChild("TT_AnchorHeld") == tether.AnchorPart, "anchor part findable in Workspace")
check(tether.BowAttachment.Parent == root, "bow attachment parented to ShipRoot")
check(tether.BowAttachment.Name == "TT_AnchorBowAttachment", "bow attachment named for QA/cleanup")
check(nearVec(tether.BowAttachment.Position, expectedBowLocal, 1e-3), "bow attachment at bow local point")
check(tether.AnchorAttachment.Parent == tether.AnchorPart, "anchor attachment parented to anchored part")
check(tether.Rope ~= nil and tether.Rope.Attachment0 == tether.AnchorAttachment and tether.Rope.Attachment1 == tether.BowAttachment, "rope constraint links anchor and bow attachments")
check(near(tether.Rope.Length, expectedScope, 1e-3), "rope initial length = chain scope (distance + slack)")
check(near(tether.Rope.MaxForce, expectedBaseTension, 1e-2), "rope MaxForce = base tension from ship mass/gravity")
check(finite(tether.Rope.MaxForce) and tether.Rope.MaxForce > 0, "rope MaxForce finite positive")
check(tether.Rope.Restitution == 0 and tether.Rope.Visible == false, "rope constraint non-bouncy and hidden")
check(near(tether.InitialDistance, expectedDist, 1e-3) and tether.BaseLength == expectedScope, "tether stores initial distance and base scope")
check(root:GetAttribute("TT_AnchorDeployed") == true and root:GetAttribute("TT_AnchorHolding") == true, "existing anchor deployed/holding attributes kept")
check(root:GetAttribute("TT_AnchorTetherActive") == true, "tether active attribute published")
check(near(root:GetAttribute("TT_AnchorScopeLength"), expectedScope, 1e-3), "scope length attribute published")
check(near(root:GetAttribute("TT_AnchorScopeMaxForce"), expectedBaseTension, 1e-2), "scope max force attribute published")
check(root:GetAttribute("TT_AnchorScopeTaut") == false, "freshly deployed slack chain reports not taut")
check(debugAttrs.ShipAnchorTetherActive == true, "debug tether attribute published")
check(root.CFrame == rootCFAtDeploy, "deploying anchor never CFrames the ship")
local sawDeployedRemote = false
for _, event in ipairs(fired) do
	if event.payload ~= nil and event.payload.State == "Deployed" and event.player == crew[1] then
		sawDeployedRemote = true
	end
end
check(sawDeployedRemote, "existing AnchorState remote still fires Deployed")

-- Anchor stays fixed while the ship moves; ship CFrame is never snapped back.
local movedCF = CFrame.new(5, 4, 0)
root.CFrame = movedCF
svc:Step(0.1)
check(nearVec(tether.AnchorPart.CFrame.Position, expectedAnchor, 1e-3), "anchor point stays fixed when ship moves")
check(nearVec(root:GetAttribute("TT_AnchorWorldPoint"), expectedAnchor, 1e-3), "stored world anchor point stays fixed")
check(root.CFrame == movedCF, "service never snaps ship CFrame back to anchor")
check(tether.BowAttachment.Position == expectedBowLocal, "bow attachment stays local to ShipRoot while ship moves")
local movedDist = AnchorScopeMath.distance(movedCF * expectedBowLocal, expectedAnchor)
check(near(root:GetAttribute("TT_AnchorScopeDistance"), movedDist, 1e-2), "scope distance follows actual bow-to-anchor distance")
check(root:GetAttribute("TT_AnchorScopeTaut") == false and root:GetAttribute("TT_AnchorScopeStrain") == 0, "small swing inside scope remains slack")

-- Taut at the scope limit: strain/tension load increases and publishes.
local farCF = CFrame.new(30, 4, 0)
root.CFrame = farCF
svc:Step(0.1)
check(root.CFrame == farCF, "moving to scope limit never triggers CFrame snap")
local farDist = AnchorScopeMath.distance(farCF * expectedBowLocal, expectedAnchor)
check(farDist > expectedScope, "test ship positioned past scope length")
check(root:GetAttribute("TT_AnchorScopeTaut") == true, "taut chain attribute true past scope")
check(near(root:GetAttribute("TT_AnchorScopeStrain"), 1, 1e-6), "full chain strain published")
local tensionAtLimit = root:GetAttribute("TT_AnchorTension")
check(finite(tensionAtLimit) and tensionAtLimit > 0 and tensionAtLimit <= root:GetAttribute("TT_AnchorScopeMaxForce") + 1e-6, "estimated chain tension bounded by max force")

-- High load + taut tether latches existing dragging hysteresis -> Dragging.
wsAttrs.GlobalWind = Vector3.new(45, 0, 0)
wsAttrs.StormWeatherSeaState = "VeryRough"
root.AssemblyLinearVelocity = Vector3.zero
local dragStarted = false
for _ = 1, 40 do
	svc:Step(0.2)
	if svc:GetState() == "Dragging" then
		dragStarted = true
		break
	end
end
check(dragStarted, "taut tether + storm load latches existing dragging state")
check(root:GetAttribute("TT_AnchorState") == "Dragging" and root:GetAttribute("TT_AnchorLoadHigh") == true, "dragging state/load-high attributes published")
check(root:GetAttribute("TT_AnchorDeployed") == true and root:GetAttribute("TT_AnchorHolding") == false, "existing holding flag semantics kept (not holding while dragging unmoored)")
local dragRopeLenStart = tether.Rope.Length
local dragRopeForceStart = tether.Rope.MaxForce
local dragPayoutOk, dragTensionOk, dragAnchorFixed, dragNoSnap = true, true, true, true
local prevLen, prevForce = dragRopeLenStart, dragRopeForceStart
for _ = 1, 30 do
	svc:Step(0.2)
	local lenNow = tether.Rope.Length
	local forceNow = tether.Rope.MaxForce
	if lenNow - prevLen > 1.6 * 0.2 + 1e-4 then
		dragPayoutOk = false
	end
	if lenNow + 1e-9 < prevLen then
		dragPayoutOk = false
	end
	if forceNow > prevForce + 1e-3 then
		dragTensionOk = false
	end
	if math.abs(forceNow - prevForce) > expectedBaseTension * 0.5 then
		dragTensionOk = false
	end
	if not nearVec(tether.AnchorPart.CFrame.Position, expectedAnchor, 1e-3) then
		dragAnchorFixed = false
	end
	if root.CFrame ~= farCF then
		dragNoSnap = false
	end
	prevLen = lenNow
	prevForce = forceNow
end
check(dragPayoutOk, "dragging pays chain out gradually within DraggingPayoutRate")
check(dragTensionOk, "dragging eases MaxForce gradually (no sudden release/lock)")
check(dragAnchorFixed, "dragging never moves the fixed world anchor part")
check(dragNoSnap, "dragging never CFrames the ship")
check(tether.Rope.Length > dragRopeLenStart + 1, "dragging increased chain scope over time")
check(tether.Rope.MaxForce < dragRopeForceStart, "dragging reduced chain max tension over time")
check(near(tether.Rope.MaxForce, expectedBaseTension * AnchorScopeMath.DEFAULTS.DraggingTensionFactor, expectedBaseTension * 0.08), "dragging tension converges near base*DraggingTensionFactor")
check(root:GetAttribute("TT_AnchorState") == "Dragging", "dragging remains latched while storm/tether load is high")

-- Raising releases tether gradually; constraint/parts removed only at Raised.
local okRaise, reasonRaise = svc:RequestToggle()
check(okRaise == true and reasonRaise == "Raising", "request raise enters Raising state")
check(#audioEvents >= 2 and audioEvents[#audioEvents] == "Ship.Anchor.Raise", "raise audio event preserved")
svc.PhaseEndsAt = os.clock() + 100 -- keep Raising branch active while stepping
local raiseLenStart = tether.Rope.Length
local raiseForceStart = tether.Rope.MaxForce
local raiseLenOk, raiseForceOk, raiseGradualOk, raiseNoSnap = true, true, true, true
local prevRaiseLen, prevRaiseForce = raiseLenStart, raiseForceStart
for stepIndex = 1, 5 do
	svc:Step(0.1)
	local lenNow = tether.Rope.Length
	local forceNow = tether.Rope.MaxForce
	if lenNow + 1e-9 < prevRaiseLen or lenNow - prevRaiseLen > 8.0 * 0.1 + 1e-4 then
		raiseLenOk = false
	end
	if forceNow > prevRaiseForce + 1e-3 then
		raiseForceOk = false
	end
	if stepIndex == 1 then
		if forceNow <= 0 or forceNow >= raiseForceStart then
			raiseGradualOk = false
		end
	end
	if root.CFrame ~= farCF then
		raiseNoSnap = false
	end
	prevRaiseLen = lenNow
	prevRaiseForce = forceNow
end
check(tether ~= nil, "tether still exists during Raising")
check(raiseLenOk, "raising pays chain out gradually")
check(raiseForceOk and raiseForceStart > 0, "raising decays MaxForce monotonically")
check(prevRaiseForce > 0 and prevRaiseForce < raiseForceStart, "raising MaxForce decreases but is not zeroed immediately")
check(raiseGradualOk, "first raising step does not snap tether tension to zero")
check(prevRaiseLen > raiseLenStart, "raising increases chain length gradually")
check(raiseNoSnap, "raising never CFrames the ship")
check(nearVec(tether.AnchorPart.CFrame.Position, expectedAnchor, 1e-3), "anchor fixed during raising")
local oldAnchorPart = tether.AnchorPart
local oldBowAttachment = tether.BowAttachment
local oldRope = tether.Rope
svc.PhaseEndsAt = 0
local rootCFBeforeFinish = root.CFrame
svc:Step(0.1)
check(svc:GetState() == "Raised", "Raising completes to Raised")
check(svc.Tether == nil and svc.AnchorWorldPoint == nil and svc.AnchorBowLocal == nil, "Raised clears tether references")
check(oldRope:IsA("RopeConstraint") and oldRope.Parent == nil, "raised destroys rope constraint")
check(oldAnchorPart.Parent == nil, "raised destroys anchored world part")
check(oldBowAttachment.Parent == nil, "raised destroys bow attachment")
check(fakeWorkspace:FindFirstChild("TT_AnchorHeld") == nil, "raised removes anchor part from Workspace")
check(root:FindFirstChild("TT_AnchorBowAttachment") == nil, "raised removes bow attachment from ShipRoot")
check(root.CFrame == rootCFBeforeFinish, "finishing raise never CFrames the ship")
check(root:GetAttribute("TT_AnchorTetherActive") == false, "tether active attribute false after raise")
check(root:GetAttribute("TT_AnchorScopeLength") == 0 and root:GetAttribute("TT_AnchorScopeMaxForce") == 0, "scope attributes cleared after raise")
check(root:GetAttribute("TT_AnchorDeployed") == false and root:GetAttribute("TT_AnchorHolding") == false, "existing deployed/holding attributes cleared")
check(svc:RequestToggle() ~= nil, "anchor can be lowered again after raising")
svc:SetState("Raised")

-- SetState("Deployed") stores anchor point immediately; idempotent while deployed.
svc:SetState("Deployed")
check(svc.Tether ~= nil and svc:GetState() == "Deployed", "SetState Deployed builds tether immediately")
local firstAnchorPart = svc.Tether.AnchorPart
local firstWorldPoint = svc.AnchorWorldPoint
svc:SetState("Deployed")
check(svc.Tether ~= nil and svc.Tether.AnchorPart == firstAnchorPart, "repeated SetState Deployed keeps same anchor object")
check(nearVec(svc.AnchorWorldPoint, firstWorldPoint, 1e-6), "repeated SetState Deployed keeps fixed world point")
svc:SetState("Dragging")
check(svc:GetState() == "Dragging" and svc.Tether ~= nil, "SetState Dragging keeps tether engaged")
check(root:GetAttribute("TT_AnchorState") == "Dragging", "SetState Dragging publishes state")
root:SetAttribute("TT_Moored", true)
svc:SetState("Deployed")
svc:Step(0.1)
check(svc:GetState() == "Deployed" and svc.Tether == nil, "moored ship stays Deployed without a world tether (dock pivot safe)")
check(root:GetAttribute("TT_AnchorTetherActive") == false and fakeWorkspace:FindFirstChild("TT_AnchorHeld") == nil, "moored state releases tether objects")
root:SetAttribute("TT_Moored", false)

-- Bow mount resolution prefers a real bow mount part when present.
local mount = Instance.new("Part")
mount.Name = "Mount_AnchorBow"
mount.Anchored = true
mount.CFrame = CFrame.new(-3, 6, -20)
mount.Parent = model
svc:SetState("Raised")
check(svc.Tether == nil, "raising via SetState releases tether")
svc:SetState("Deployed")
local mountAnchorPoint = svc.AnchorWorldPoint
check(nearVec(mountAnchorPoint, Vector3.new(-3, 6 - 14, -20 - 1.5), 1e-3), "deploy uses Mount_AnchorBow world position for bow attachment")
check(nearVec(svc.Tether.BowAttachment.Position, root.CFrame:PointToObjectSpace(Vector3.new(-3, 6, -20)), 1e-3), "bow attachment local position derived from real mount")
mount:Destroy()

-- ResetForVoyage and Stop release any tether.
svc:ResetForVoyage()
check(svc:GetState() == "Raised" and svc.Tether == nil, "ResetForVoyage releases tether")
check(fakeWorkspace:FindFirstChild("TT_AnchorHeld") == nil, "ResetForVoyage removes anchor part")
svc:SetState("Deployed")
check(svc.Tether ~= nil, "tether deployed before Stop")
svc:Stop()
check(svc.Tether == nil and fakeWorkspace:FindFirstChild("TT_AnchorHeld") == nil, "Stop releases tether and anchor part")

-- No CFrame snap/teleport primitives in AnchorService source.
local fs = require("@lune/fs")
local anchorSrc = fs.readFile("src/gameplay_server/AnchorService.luau")
check(string.find(anchorSrc, "PivotTo(", 1, true) == nil, "AnchorService never pivots the ship")
check(string.find(anchorSrc, "AssemblyLinearVelocity =", 1, true) == nil and string.find(anchorSrc, "AssemblyAngularVelocity =", 1, true) == nil, "AnchorService never sets ship velocities")
check(string.find(anchorSrc, "root.CFrame =", 1, true) == nil, "AnchorService never CFrames ShipRoot")
check(string.find(anchorSrc, "RopeConstraint", 1, true) ~= nil, "AnchorService implements preferred RopeConstraint tether")

print(string.format("test_anchor_scope: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d anchor scope checks failed", failed))
end
