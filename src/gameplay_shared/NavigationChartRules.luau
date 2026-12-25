--!strict
--[[
NavigationChartRules - pure chart decision helpers: marker category/hazard
resolution, bearing/distance/course hints and readout lines. Used by
NavigationHUD so the chart explains what a pin means and which way to steer.
No services or Instances.
]]

local NavigationChartRules = {}

local DIRECTION_LABELS = {
	"ahead",
	"front-right",
	"right",
	"rear-right",
	"astern",
	"rear-left",
	"left",
	"front-left",
}

local POI_TYPE_LABELS = {
	StartingBase = "Home Port",
	WreckField = "Wreck Field",
	Lighthouse = "Landmark",
	Reef = "Hazard",
	Hazard = "Hazard",
	Island = "Island",
	Event = "Active Event",
}

local function finite(value: any, fallback: number): number
	local n = tonumber(value)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return fallback
	end
	return n
end

local function flat(position: any): (number, number)
	if type(position) == "table" or type(position) == "userdata" then
		local okX, x = pcall(function()
			return position.X
		end)
		local okZ, z = pcall(function()
			return position.Z
		end)
		if okX and okZ then
			return finite(x, 0), finite(z, 0)
		end
	end
	return 0, 0
end

local function wrapDegrees(value: number): number
	return (value % 360 + 360) % 360
end

local function cardinal(degrees: number): string
	local names = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }
	local index = (math.floor((wrapDegrees(degrees) + 22.5) / 45) % 8) + 1
	return names[index]
end

local function bearingBetween(fromPosition: any, toPosition: any): number
	local fx, fz = flat(fromPosition)
	local tx, tz = flat(toPosition)
	local dx, dz = tx - fx, tz - fz
	if math.abs(dx) + math.abs(dz) < 1e-5 then
		return 0
	end
	return wrapDegrees(math.deg(math.atan2(dx, -dz)))
end

local function distanceBetween(fromPosition: any, toPosition: any): number
	local fx, fz = flat(fromPosition)
	local tx, tz = flat(toPosition)
	local dx, dz = tx - fx, tz - fz
	return math.sqrt(dx * dx + dz * dz)
end

function NavigationChartRules.DirectionFor(relativeDegrees: any): string
	local rel = finite(relativeDegrees, 0)
	if rel >= -22.5 and rel <= 22.5 then
		return "ahead"
	elseif rel > 22.5 and rel <= 67.5 then
		return "front-right"
	elseif rel > 67.5 and rel <= 112.5 then
		return "right"
	elseif rel > 112.5 and rel <= 157.5 then
		return "rear-right"
	elseif rel < -22.5 and rel >= -67.5 then
		return "front-left"
	elseif rel < -67.5 and rel >= -112.5 then
		return "left"
	elseif rel < -112.5 and rel >= -157.5 then
		return "rear-left"
	end
	return "astern"
end

function NavigationChartRules.CourseHint(relativeDegrees: any): string
	local rel = finite(relativeDegrees, 0)
	local mag = math.floor(math.abs(rel) + 0.5)
	if mag <= 5 then
		return "On course — hold heading"
	end
	if rel > 0 then
		return string.format("Turn ~%d° starboard", mag)
	end
	return string.format("Turn ~%d° port", mag)
end

function NavigationChartRules.HazardLevel(marker: any): string?
	if type(marker) ~= "table" then
		return nil
	end
	if marker.Hazard == false then
		return nil
	end
	local level = marker.HazardLevel
	if level == true or marker.Hazard == true then
		return "High"
	end
	if level == "High" or level == "Medium" or level == "Low" then
		return level
	end
	local category = marker.Category
	if category == "Hazard" or category == "Reef" or category == "Rocks" then
		return "Medium"
	end
	return nil
end

function NavigationChartRules.CategoryFor(marker: any, poiCatalog: any?): string
	if type(marker) ~= "table" then
		return "Point of Interest"
	end
	if NavigationChartRules.HazardLevel(marker) ~= nil then
		return "Hazard"
	end
	if type(marker.Category) == "string" and marker.Category ~= "" then
		local mapped = POI_TYPE_LABELS[marker.Category]
		return mapped or marker.Category
	end
	local poiId = marker.PoiId or marker.Id
	local places = type(poiCatalog) == "table" and poiCatalog.Places or nil
	local poi = type(places) == "table" and poiId ~= nil and places[poiId] or nil
	if type(poi) == "table" and type(poi.POIType) == "string" then
		return POI_TYPE_LABELS[poi.POIType] or poi.POIType
	end
	return "Point of Interest"
end

function NavigationChartRules.Describe(marker: any, shipPosition: any, headingDegrees: any, poiCatalog: any?): any
	if type(marker) ~= "table" then
		return nil
	end
	local heading = wrapDegrees(finite(headingDegrees, 0))
	local position = marker.Position
	local bearing = bearingBetween(shipPosition, position)
	local relative = (bearing - heading + 180) % 360 - 180
	local distance = distanceBetween(shipPosition, position)
	local category = NavigationChartRules.CategoryFor(marker, poiCatalog)
	local hazard = NavigationChartRules.HazardLevel(marker)
	local name = if type(marker.Name) == "string" and marker.Name ~= "" then marker.Name else tostring(marker.Id or "Landmark")
	local prefix = if hazard ~= nil then "! " else ""
	local displayLabel = string.format("%s%s · %s", prefix, name, category)
	return {
		Id = marker.Id,
		Name = name,
		Category = category,
		Hazard = hazard ~= nil,
		HazardLevel = hazard,
		Position = position,
		BearingDeg = bearing,
		BearingCardinal = cardinal(bearing),
		RelativeDeg = relative,
		Direction = NavigationChartRules.DirectionFor(relative),
		DistanceStuds = distance,
		CourseHint = NavigationChartRules.CourseHint(relative),
		DisplayLabel = displayLabel,
	}
end

function NavigationChartRules.DescribeLines(describe: any): { string }
	local lines = {}
	if type(describe) ~= "table" then
		return lines
	end
	local hazardPrefix = if describe.Hazard == true then "HAZARD" .. (if type(describe.HazardLevel) == "string" then " (" .. describe.HazardLevel .. ")" else "") .. " · " else ""
	table.insert(lines, string.format("%s%s", hazardPrefix, tostring(describe.Name)))
	table.insert(lines, tostring(describe.Category))
	table.insert(lines, string.format("Bearing %03d° %s", math.floor((tonumber(describe.BearingDeg) or 0) + 0.5) % 360, tostring(describe.BearingCardinal)))
	table.insert(lines, "Relative: " .. tostring(describe.Direction))
	table.insert(lines, string.format("Distance: %d studs", math.floor((tonumber(describe.DistanceStuds) or 0) + 0.5)))
	table.insert(lines, "Course: " .. tostring(describe.CourseHint))
	if describe.Hazard == true then
		table.insert(lines, "Warning: hazard — keep clear or steer around it.")
	end
	return lines
end

function NavigationChartRules.DescribeText(describe: any): string
	return table.concat(NavigationChartRules.DescribeLines(describe), "\n")
end

--- Chooses the selected waypoint if present, otherwise the nearest known marker.
function NavigationChartRules.PickTarget(markers: any, shipPosition: any, headingDegrees: any, waypointId: string?, poiCatalog: any?): any
	if type(markers) ~= "table" then
		return nil
	end
	local chosen = nil
	if waypointId ~= nil and markers[waypointId] ~= nil then
		chosen = markers[waypointId]
	end
	if chosen ~= nil then
		return NavigationChartRules.Describe(chosen, shipPosition, headingDegrees, poiCatalog)
	end
	local best, bestDist = nil, math.huge
	for _, marker in pairs(markers) do
		if type(marker) == "table" then
			local d = distanceBetween(shipPosition, marker.Position)
			if d < bestDist then
				best, bestDist = marker, d
			end
		end
	end
	if best == nil then
		return nil
	end
	return NavigationChartRules.Describe(best, shipPosition, headingDegrees, poiCatalog)
end

function NavigationChartRules.ReadoutText(markers: any, shipPosition: any, headingDegrees: any, waypointId: string?, poiCatalog: any?): string
	local target = NavigationChartRules.PickTarget(markers, shipPosition, headingDegrees, waypointId, poiCatalog)
	if target == nil then
		return "No landmarks charted yet.\nSail within sighting range or discover a POI to add it to the chart."
	end
	local lines = NavigationChartRules.DescribeLines(target)
	if waypointId == nil or waypointId == "" then
		table.insert(lines, "(nearest known landmark — select one to set a waypoint)")
	end
	return table.concat(lines, "\n")
end

--- Active event line with approximate expiry (seconds remaining, never exact reward info).
function NavigationChartRules.EventLine(event: any, shipPosition: any, headingDegrees: any, now: number?): any
	if type(event) ~= "table" then
		return nil
	end
	local describe = NavigationChartRules.Describe({
		Id = event.Id or "Event",
		Name = event.Name or "Active event",
		Position = event.Position,
		Category = "Active Event",
	}, shipPosition, headingDegrees)
	if describe == nil then
		return nil
	end
	local expiresAt = tonumber(event.ExpiresAt) or 0
	local remaining = if expiresAt > 0 and now ~= nil then math.max(0, expiresAt - now) else 0
	describe.RemainingSeconds = remaining
	describe.ExpiryText = if remaining > 0 then string.format("Ends in ~%ds", math.ceil(remaining)) else nil
	return describe
end

function NavigationChartRules.LegendText(): string
	return "Brass = landmark · Red ! = hazard · Teal = waypoint · Bearing from ship heading"
end

return table.freeze({
	DirectionLabels = table.freeze(DIRECTION_LABELS),
	PoiTypeLabels = table.freeze(POI_TYPE_LABELS),
	DirectionFor = NavigationChartRules.DirectionFor,
	CourseHint = NavigationChartRules.CourseHint,
	HazardLevel = NavigationChartRules.HazardLevel,
	CategoryFor = NavigationChartRules.CategoryFor,
	Describe = NavigationChartRules.Describe,
	DescribeLines = NavigationChartRules.DescribeLines,
	DescribeText = NavigationChartRules.DescribeText,
	PickTarget = NavigationChartRules.PickTarget,
	ReadoutText = NavigationChartRules.ReadoutText,
	EventLine = NavigationChartRules.EventLine,
	LegendText = NavigationChartRules.LegendText,
})
