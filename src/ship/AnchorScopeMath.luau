--!strict
--[[
AnchorScopeMath - pure geometry, tension and scope stepping helpers shared by
AnchorService and Lune tests.

Model:
  * When the anchor finishes deploying AnchorService freezes a world anchor
    point under the bow (AnchorDropDepth below the bow) and attaches a
    RopeConstraint between a bow Attachment on ShipRoot and an anchored part
    at that point.
  * ScopeLength is the chain length: initial bow-to-anchor distance plus
    ScopeSlack.  The bow can swing freely inside that sphere; tension only
    appears when the ship pulls the chain straight.
  * stepScope() is the pure scope state machine used by AnchorService every
    heartbeat: Deployed holds/reels tension with a gentle load boost (telegraph),
    Dragging pays chain out gradually and relaxes MaxForce toward
    DraggingTensionFactor, Raising pays out and decays MaxForce to zero so the
    tether never snaps or locks the ship.  No helper ever moves or snaps the
    ship CFrame.
  * springTension() is the compliant damped-spring with max tension used for
    tension telemetry / tests.
]]

local AnchorScopeMath = {}

local DEFAULTS = {
	-- Bow local point fallback (matches ShipAnchorVisualController's fallback).
	FallbackLength = 56.0,
	BowY = 0.5,
	BowZFactor = 0.42,
	-- World anchor point relative to the bow at deployment.
	AnchorDropDepth = 14.0,
	AnchorForwardOffset = 1.5,
	-- Chain scope.
	ScopeSlack = 8.0,
	MinScope = 10.0,
	MaxScope = 90.0,
	StrainBand = 2.0, -- studs of pull before full load/tension telegraph
	TautEpsilon = 0.001,
	-- Tension / MaxForce.
	MassFallback = 1850.0,
	GravityFallback = 35.02,
	TensionMassFactor = 1.15,
	MinTension = 4000.0,
	MaxTension = 300000.0,
	LoadTensionBoost = 0.35, -- +35% max tension at load 1 (telegraph before drag)
	DraggingTensionFactor = 0.28, -- chain tension after dragging begins
	-- Scope stepping rates.
	DraggingPayoutRate = 1.6, -- studs/s of chain paid out while dragging
	DraggingBlendRate = 1.5, -- 1/s blend into dragging relief
	DraggingRecoverRate = 1.0, -- 1/s blend back to Deployed tension
	TensionResponse = 2.5, -- 1/s exponential response for MaxForce
	RaisePayoutRate = 8.0, -- studs/s of chain paid out while raising
	RaiseResponse = 2.5, -- 1/s decay of MaxForce while raising
	ReleaseThreshold = 1.0, -- force below which the tether is fully released
	-- Damped spring defaults (pure helper / telemetry).
	SpringStiffness = 6000.0, -- force per stud of extension
	SpringDamping = 900.0, -- force per (stud/s) of extension rate
}

AnchorScopeMath.DEFAULTS = table.freeze(DEFAULTS)

local function safeNumber(value: any, fallback: number): number
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return value
end

local function nonNeg(value: any, fallback: number): number
	local v = safeNumber(value, fallback)
	if v < 0 then
		return 0
	end
	return v
end

local function clamp01(value: any): number
	local v = safeNumber(value, 0)
	if v < 0 then
		return 0
	elseif v > 1 then
		return 1
	end
	return v
end

local function finiteVector(value: any, fallback: any): any
	if typeof(value) ~= "Vector3" then
		return fallback
	end
	local x, y, z = value.X, value.Y, value.Z
	if x ~= x or y ~= y or z ~= z or x == math.huge or y == math.huge or z == math.huge then
		return fallback
	end
	if x == -math.huge or y == -math.huge or z == -math.huge then
		return fallback
	end
	return value
end

local function approach(current: number, target: number, rate: number, dt: number): number
	if dt <= 0 then
		return current
	end
	if rate <= 0 then
		return target
	end
	local alpha = 1 - math.exp(-rate * dt)
	return current + (target - current) * alpha
end

--- Merge user overrides over DEFAULTS into a fresh config table.
function AnchorScopeMath.resolveConfig(overrides: any): any
	local out = {}
	for key, value in pairs(DEFAULTS) do
		out[key] = value
	end
	if type(overrides) == "table" then
		for key, value in pairs(overrides) do
			if value ~= nil then
				out[key] = value
			end
		end
	end
	return out
end

--- ShipRoot-local bow point used when no bow mount part/attachment exists.
function AnchorScopeMath.bowLocalPoint(opts: any?): any
	local cfg = if type(opts) == "table" then opts else {}
	local length = safeNumber(cfg.Length or cfg.ShipLength, DEFAULTS.FallbackLength)
	if length <= 0 then
		length = DEFAULTS.FallbackLength
	end
	local y = safeNumber(cfg.BowY, DEFAULTS.BowY)
	local zFactor = safeNumber(cfg.BowZFactor, DEFAULTS.BowZFactor)
	return Vector3.new(0, y, -length * zFactor)
end

--- Fixed world anchor point from the bow position at deployment.  The Y is
--- AnchorDropDepth below the bow (or explicit AnchorY); XZ keeps the bow
--- position plus a small forward offset along the horizontalized forward.
function AnchorScopeMath.anchorPointFromBow(bowWorld: any, forwardWorld: any?, opts: any?): any
	local cfg = if type(opts) == "table" then opts else {}
	local bow = finiteVector(bowWorld, Vector3.new(0, 0, 0))
	local forward = finiteVector(forwardWorld, Vector3.new(0, 0, -1))
	local fx, fz = forward.X, forward.Z
	local mag = math.sqrt(fx * fx + fz * fz)
	if mag ~= mag or mag < 1e-6 then
		fx, fz = 0, -1
	else
		fx /= mag
		fz /= mag
	end
	local offset = safeNumber(cfg.AnchorForwardOffset, DEFAULTS.AnchorForwardOffset)
	local depth = nonNeg(cfg.AnchorDropDepth, DEFAULTS.AnchorDropDepth)
	local anchorY = safeNumber(cfg.AnchorY, bow.Y - depth)
	return Vector3.new(bow.X + fx * offset, anchorY, bow.Z + fz * offset)
end

--- Straight-line distance between two world points (safe for bad inputs).
function AnchorScopeMath.distance(a: any, b: any): number
	local pa = finiteVector(a, Vector3.new(0, 0, 0))
	local pb = finiteVector(b, Vector3.new(0, 0, 0))
	local dx, dy, dz = pa.X - pb.X, pa.Y - pb.Y, pa.Z - pb.Z
	local d = math.sqrt(dx * dx + dy * dy + dz * dz)
	if d ~= d or d == math.huge then
		return 0
	end
	return d
end

--- Chain scope length from the fixed anchor point and current bow position.
function AnchorScopeMath.scopeLength(anchorPoint: any, bowWorld: any, opts: any?): number
	local cfg = if type(opts) == "table" then opts else {}
	local dist = AnchorScopeMath.distance(bowWorld, anchorPoint)
	local slack = nonNeg(cfg.ScopeSlack, DEFAULTS.ScopeSlack)
	local minScope = math.max(0.1, nonNeg(cfg.MinScope, DEFAULTS.MinScope))
	local maxScope = math.max(minScope, nonNeg(cfg.MaxScope, DEFAULTS.MaxScope))
	return math.clamp(dist + slack, minScope, maxScope)
end

--- Scope geometry for a bow position, fixed anchor and current chain length.
--- Direction points from the bow toward the anchor (the tension direction on
--- the ship).  Taut is true when the chain is essentially straight.
function AnchorScopeMath.tetherGeometry(bowWorld: any, anchorPoint: any, scopeLen: any): any
	local bow = finiteVector(bowWorld, Vector3.new(0, 0, 0))
	local anchor = finiteVector(anchorPoint, Vector3.new(0, 0, 0))
	local dx, dy, dz = bow.X - anchor.X, bow.Y - anchor.Y, bow.Z - anchor.Z
	local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
	if dist ~= dist or dist == math.huge then
		dist = 0
		dx, dy, dz = 0, 0, 0
	end
	local length = math.max(0, safeNumber(scopeLen, 0))
	local toAnchor
	local anchorToBow
	if dist > 1e-6 then
		local inv = 1 / dist
		toAnchor = Vector3.new(-dx * inv, -dy * inv, -dz * inv)
		anchorToBow = Vector3.new(dx * inv, dy * inv, dz * inv)
	else
		toAnchor = Vector3.new(0, 1, 0)
		anchorToBow = Vector3.new(0, -1, 0)
	end
	local slack = length - dist
	local taut
	if length <= 1e-6 then
		taut = dist > 1e-6
	else
		taut = dist >= length - DEFAULTS.TautEpsilon
	end
	return {
		Distance = dist,
		ScopeLength = length,
		Slack = slack,
		Extension = math.max(0, dist - length),
		Taut = taut,
		Direction = toAnchor,
		AnchorToBow = anchorToBow,
	}
end

--- How close the chain is to taut, in [0, 1].  Zero while the bow is inside the
--- scope by at least StrainBand studs; one at/over the scope length.  This is
--- the strain term fed into AnchorService's existing load/hysteresis pipeline.
function AnchorScopeMath.tetherStrain(dist: any, scopeLen: any, opts: any?): number
	local cfg = if type(opts) == "table" then opts else {}
	local d = nonNeg(dist, 0)
	local length = nonNeg(scopeLen, 0)
	if length <= 1e-6 then
		return 0
	end
	local band = math.max(0.01, nonNeg(cfg.StrainBand, DEFAULTS.StrainBand))
	local startDist = length - band
	if startDist < 0 then
		startDist = 0
	end
	if d <= startDist then
		return 0
	end
	local span = length - startDist
	if span <= 1e-6 then
		return 1
	end
	return clamp01((d - startDist) / span)
end

--- Base RopeConstraint MaxForce from ship mass and world gravity, clamped.
function AnchorScopeMath.computeBaseTension(mass: any, gravity: any?, opts: any?): number
	local cfg = if type(opts) == "table" then opts else {}
	local m = safeNumber(mass, 0)
	if m <= 0 then
		m = safeNumber(cfg.MassFallback, DEFAULTS.MassFallback)
	end
	m = math.max(0, m)
	local g = safeNumber(gravity, DEFAULTS.GravityFallback)
	if g <= 0 then
		g = DEFAULTS.GravityFallback
	end
	local factor = nonNeg(cfg.TensionMassFactor, DEFAULTS.TensionMassFactor)
	local minT = nonNeg(cfg.MinTension, DEFAULTS.MinTension)
	local maxT = math.max(minT, nonNeg(cfg.MaxTension, DEFAULTS.MaxTension))
	local tension = m * g * factor
	if tension ~= tension or tension == math.huge then
		return minT
	end
	return math.clamp(tension, minT, maxT)
end

--- Compliant damped spring with max tension (pure helper / telemetry model).
--- Tension only pulls when the bow is past the chain scope; slack chain
--- contributes zero.  Damping opposes the extension rate (shock absorption).
function AnchorScopeMath.springTension(bowWorld: any, bowVelocity: any?, anchorPoint: any, scopeLen: any, opts: any?): any
	local cfg = if type(opts) == "table" then opts else {}
	local geom = AnchorScopeMath.tetherGeometry(bowWorld, anchorPoint, scopeLen)
	local dir = geom.Direction
	local vel = finiteVector(bowVelocity, Vector3.new(0, 0, 0))
	local vAlong = vel.X * dir.X + vel.Y * dir.Y + vel.Z * dir.Z -- + toward anchor
	local extensionRate = -vAlong -- + when moving away from anchor
	local k = nonNeg(cfg.SpringStiffness, DEFAULTS.SpringStiffness)
	local d = nonNeg(cfg.SpringDamping, DEFAULTS.SpringDamping)
	local maxT = math.max(0, safeNumber(cfg.MaxTension, DEFAULTS.MaxTension))
	local raw = 0
	if geom.Extension > 0 then
		raw = k * geom.Extension - d * extensionRate
	end
	local magnitude = math.clamp(raw, 0, maxT)
	if magnitude ~= magnitude or magnitude == math.huge then
		magnitude = 0
	end
	return {
		Magnitude = magnitude,
		Direction = dir,
		Extension = geom.Extension,
		ExtensionRate = extensionRate,
		Taut = geom.Taut,
	}
end

--- Estimated chain tension for telemetry: strain * current MaxForce.
function AnchorScopeMath.tensionEstimate(strain: any, maxForce: any): number
	local s = clamp01(strain)
	local f = nonNeg(maxForce, 0)
	local value = s * f
	if value ~= value or value == math.huge then
		return 0
	end
	return value
end

--- Advance the scope/tether state for one step.  Never mutates `state`.
--- Phases:
---   Deployed: hold length, MaxForce responds to load up to a boost (telegraph)
---   Dragging: pay chain out gradually, relax MaxForce toward DraggingTensionFactor
---   Raising : pay chain out and decay MaxForce toward zero (gradual release)
---   other   : released (MaxForce 0)
--- Returns a fresh state { Length, MaxForce, BaseLength, BaseMaxForce,
--- DraggingBlend, Released }.
function AnchorScopeMath.stepScope(state: any, ctx: any, opts: any?): any
	local cfg = if type(opts) == "table" then opts else {}
	local context = if type(ctx) == "table" then ctx else {}
	local prev = if type(state) == "table" then state else {}
	local phase = context.Phase
	local dt = math.clamp(nonNeg(context.Dt, 0), 0, 0.25)
	local load = clamp01(context.Load)
	local minScope = math.max(0.1, nonNeg(cfg.MinScope, DEFAULTS.MinScope))
	local maxScope = math.max(minScope, nonNeg(cfg.MaxScope, DEFAULTS.MaxScope))
	local absMaxTension = math.max(0, nonNeg(cfg.MaxTension, DEFAULTS.MaxTension))

	local baseLength = math.clamp(safeNumber(prev.BaseLength, safeNumber(prev.Length, minScope)), minScope, maxScope)
	local baseMaxForce = math.max(0, safeNumber(prev.BaseMaxForce, safeNumber(context.BaseMaxForce, 0)))
	if baseMaxForce > absMaxTension and absMaxTension > 0 then
		baseMaxForce = absMaxTension
	end
	local length = math.clamp(safeNumber(prev.Length, baseLength), minScope, maxScope)
	local maxForce = math.max(0, safeNumber(prev.MaxForce, baseMaxForce))
	local draggingBlend = clamp01(prev.DraggingBlend)
	local released = prev.Released == true

	local response = math.max(0, nonNeg(cfg.TensionResponse, DEFAULTS.TensionResponse))
	local boost = math.max(0, nonNeg(cfg.LoadTensionBoost, DEFAULTS.LoadTensionBoost))
	local dragFactor = nonNeg(cfg.DraggingTensionFactor, DEFAULTS.DraggingTensionFactor)

	if phase == "Deployed" then
		released = false
		local recover = math.max(0, nonNeg(cfg.DraggingRecoverRate, DEFAULTS.DraggingRecoverRate))
		draggingBlend = math.max(0, draggingBlend - recover * dt)
		local targetFactor = (1 + boost * load) * (1 - draggingBlend) + dragFactor * draggingBlend
		local targetForce = math.min(baseMaxForce * targetFactor, absMaxTension)
		maxForce = approach(maxForce, targetForce, response, dt)
	elseif phase == "Dragging" then
		released = false
		local blendRate = math.max(0, nonNeg(cfg.DraggingBlendRate, DEFAULTS.DraggingBlendRate))
		draggingBlend = math.min(1, draggingBlend + blendRate * dt)
		local payoutRate = math.max(0, nonNeg(cfg.DraggingPayoutRate, DEFAULTS.DraggingPayoutRate))
		length = math.min(maxScope, length + payoutRate * dt)
		local targetFactor = (1 + boost * load) * (1 - draggingBlend) + dragFactor * draggingBlend
		local targetForce = math.min(baseMaxForce * targetFactor, absMaxTension)
		maxForce = approach(maxForce, targetForce, response, dt)
	elseif phase == "Raising" then
		local blendRate = math.max(0, nonNeg(cfg.DraggingRecoverRate, DEFAULTS.DraggingRecoverRate))
		draggingBlend = math.max(0, draggingBlend - blendRate * dt)
		local payoutRate = math.max(0, nonNeg(cfg.RaisePayoutRate, DEFAULTS.RaisePayoutRate))
		length = math.min(maxScope, length + payoutRate * dt)
		local raiseResponse = math.max(0, nonNeg(cfg.RaiseResponse, DEFAULTS.RaiseResponse))
		maxForce = approach(maxForce, 0, raiseResponse, dt)
		local threshold = nonNeg(cfg.ReleaseThreshold, DEFAULTS.ReleaseThreshold)
		if maxForce <= threshold then
			maxForce = 0
			released = true
		end
	else
		maxForce = 0
		released = true
	end

	if maxForce < 0 or maxForce ~= maxForce or maxForce == math.huge then
		maxForce = 0
	end
	if length < minScope then
		length = minScope
	elseif length > maxScope then
		length = maxScope
	end
	if length ~= length or length == math.huge then
		length = baseLength
	end

	return {
		Length = length,
		MaxForce = maxForce,
		BaseLength = baseLength,
		BaseMaxForce = baseMaxForce,
		DraggingBlend = draggingBlend,
		Released = released,
	}
end

return AnchorScopeMath
