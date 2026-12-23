--!nonstrict
--[[
WaterfallCrossingController - pure plane-crossing state machine for the cave
waterfall introduction.

The gate plane is defined by a point and an outward normal (contract: gate
LookVector = (0,0,-1) at (-420, 0, 270)).  A ship starts inside the cave on the
negative side and crosses toward positive signed distance.

Pure math only (works with any Vector3-like value supporting -, :Dot, .Unit,
.Magnitude); no Instance/global access, so Lune tests require it directly.

local crossing = WaterfallCrossingController.new({
    planePoint = Vector3.new(-420, 0, 270),
    planeNormal = Vector3.new(0, 0, -1),
    bowGap = 0,
    sternClearMargin = 3,
})
local res = crossing:update(bowPos, sternPos)
-- res = { bowCrossed, sternCleared, insideHull, bowDistance, sternDistance, prevBowDistance, prevSternDistance }
]]

local WaterfallCrossingController = {}
WaterfallCrossingController.__index = WaterfallCrossingController

local EPSILON = 1e-6

--- Signed distance of point from plane along outward normal (+ = outside).
function WaterfallCrossingController.signedDistance(point, planePoint, planeNormal)
	local n = planeNormal
	local mag = n.Magnitude
	if mag ~= nil then
		if mag <= EPSILON then
			return 0
		end
		n = n / mag
	else
		-- Support plain {x,y,z} tables in tests.
		mag = math.sqrt(n.X * n.X + n.Y * n.Y + n.Z * n.Z)
		if mag <= EPSILON then
			return 0
		end
		n = { X = n.X / mag, Y = n.Y / mag, Z = n.Z / mag }
	end
	return (point - planePoint):Dot(n)
end

--- True when point moved from the inside (before < 0) to on/outside (after >= 0).
function WaterfallCrossingController.crossedForward(prevPoint, currPoint, planePoint, planeNormal)
	local before = WaterfallCrossingController.signedDistance(prevPoint, planePoint, planeNormal)
	local after = WaterfallCrossingController.signedDistance(currPoint, planePoint, planeNormal)
	return before < 0 and after >= 0, before, after
end

function WaterfallCrossingController.new(opts)
	opts = opts or {}
	local self = setmetatable({}, WaterfallCrossingController)
	self.planePoint = opts.planePoint
	self.planeNormal = opts.planeNormal
	self.bowGap = opts.bowGap or 0
	self.sternClearMargin = opts.sternClearMargin or 3
	self:reset()
	return self
end

function WaterfallCrossingController:reset()
	self.bowCrossed = false
	self.sternCleared = false
	self.insideHull = false
	self.hullReported = false
	self.hasPrev = false
	self.prevBowDistance = nil
	self.prevSternDistance = nil
	self.bowDistance = 0
	self.sternDistance = 0
end

function WaterfallCrossingController:setPlane(planePoint, planeNormal)
	self.planePoint = planePoint
	self.planeNormal = planeNormal
end

function WaterfallCrossingController:update(bowPos, sternPos)
	local bowDistance = WaterfallCrossingController.signedDistance(bowPos, self.planePoint, self.planeNormal) - self.bowGap
	local sternDistance = WaterfallCrossingController.signedDistance(sternPos, self.planePoint, self.planeNormal)

	local prevBow = self.prevBowDistance
	local prevStern = self.prevSternDistance

	local bowCrossed = false
	local sternCleared = false
	local hullReported = false

	if not self.bowCrossed then
		if self.hasPrev then
			bowCrossed = prevBow < 0 and bowDistance >= 0
		elseif bowDistance >= 0 then
			-- Started (or reset) already past the plane: treat as crossed once.
			bowCrossed = true
		end
		if bowCrossed then
			self.bowCrossed = true
		end
	end

	if self.bowCrossed and not self.sternCleared then
		if not self.insideHull then
			self.insideHull = true
			hullReported = true
		end
		if self.hasPrev then
			sternCleared = prevStern < self.sternClearMargin and sternDistance >= self.sternClearMargin
		elseif sternDistance >= self.sternClearMargin then
			sternCleared = true
		end
		if sternCleared then
			self.sternCleared = true
		end
	end

	self.prevBowDistance = bowDistance
	self.prevSternDistance = sternDistance
	self.bowDistance = bowDistance
	self.sternDistance = sternDistance
	self.hasPrev = true

	return {
		bowCrossed = bowCrossed,
		sternCleared = sternCleared,
		hullReported = hullReported,
		insideHull = self.bowCrossed and not self.sternCleared,
		bowDistance = bowDistance,
		sternDistance = sternDistance,
	}
end

return WaterfallCrossingController
