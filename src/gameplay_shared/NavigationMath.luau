--!strict
--[[
NavigationMath - pure bearing / heading / chart helper functions.
Project convention: ship forward = local -Z, north = world -Z.
]]

local NavigationMath = {}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function NavigationMath.wrapDegrees(value: number): number
	local v = tonumber(value) or 0
	if v ~= v or v == math.huge or v == -math.huge then
		return 0
	end
	return (v % 360 + 360) % 360
end

function NavigationMath.headingDegrees(forward: Vector3): number
	local f = flat(forward)
	if f.Magnitude < 1e-5 then
		return 0
	end
	f = f.Unit
	-- Clockwise from north (-Z): east (+X) = 90, south (+Z) = 180, west (-X) = 270.
	return (math.deg(math.atan2(f.X, -f.Z)) + 360) % 360
end

function NavigationMath.bearingDegrees(fromPosition: Vector3, toPosition: Vector3): number
	local delta = flat(toPosition - fromPosition)
	if delta.Magnitude < 1e-5 then
		return 0
	end
	return (math.deg(math.atan2(delta.X, -delta.Z)) + 360) % 360
end

function NavigationMath.distanceStuds(a: Vector3, b: Vector3): number
	return flat(b - a).Magnitude
end

function NavigationMath.relativeBearing(heading: number, bearing: number): number
	return (bearing - heading + 180) % 360 - 180
end

function NavigationMath.cardinal(degrees: number): string
	local names = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }
	local d = NavigationMath.wrapDegrees(degrees)
	local index = (math.floor((d + 22.5) / 45) % 8) + 1
	return names[index]
end

function NavigationMath.worldToChart(position: Vector3, bounds: { [string]: number }): Vector2
	local width = math.max(1, (bounds.MaxX or 1) - (bounds.MinX or 0))
	local depth = math.max(1, (bounds.MaxZ or 1) - (bounds.MinZ or 0))
	local x = math.clamp((position.X - (bounds.MinX or 0)) / width, 0, 1)
	local y = math.clamp((position.Z - (bounds.MinZ or 0)) / depth, 0, 1)
	return Vector2.new(x, y)
end

function NavigationMath.chartToWorld(chartPos: Vector2, bounds: { [string]: number }): Vector3
	local width = (bounds.MaxX or 1) - (bounds.MinX or 0)
	local depth = (bounds.MaxZ or 1) - (bounds.MinZ or 0)
	return Vector3.new(
		(bounds.MinX or 0) + chartPos.X * width,
		0,
		(bounds.MinZ or 0) + chartPos.Y * depth
	)
end

function NavigationMath.shouldShowMarker(visibility: string?, discovered: boolean?, sighted: boolean?): boolean
	local mode = tostring(visibility or "Always")
	if mode == "Always" then
		return true
	end
	if mode == "AfterSighting" then
		return discovered == true or sighted == true
	end
	if mode == "AfterDiscovery" then
		return discovered == true
	end
	-- Unknown/future visibility modes default to the safe visible contract.
	return true
end

function NavigationMath.signedDistancePct(position: Vector3, bounds: { [string]: number }): Vector2
	local p = NavigationMath.worldToChart(position, bounds)
	return Vector2.new(p.X * 2 - 1, p.Y * 2 - 1)
end

return table.freeze(NavigationMath)
