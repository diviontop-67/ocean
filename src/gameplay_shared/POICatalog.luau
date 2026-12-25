--!strict
--[[
POICatalog - authored launch landmarks. Starting Tunnel, Broken Fleet and
Lantern House are the original three; Lantern Reef, Drowned Anchorage and
Needle Pass are the first content expansion (one exploration/fishing shelf,
one deep wreck pocket and one route-challenge passage). Positions are initial
compact-map coordinates; runtime markers are tagged so level designers can
move them without touching UI code. Pure data and pure lookup helpers only.
]]

local POICatalog = {
	StartingTunnel = {
		Id = "StartingTunnel",
		DisplayName = "The Starting Tunnel",
		POIType = "StartingBase",
		RegionId = "HomeWaters",
		Position = Vector3.new(-420, 4, 320),
		DiscoveryRadius = 220,
		ApproachRadius = 45,
		MapVisibility = "Always",
		DiscoveryKey = "StartingTunnel",
		AtlasXP = 10,
		DepthBand = "Shallow",
		Hazards = { "TunnelMouth", "ReturnCorridor" },
		AllowedEvents = {},
		ExcludedEvents = { "FloatingCargo", "FishShoal", "DistressLight", "Monster" },
		Affordances = { "Refit", "Settlement", "Dock" },
		SoloViable = true,
		CrewScaling = { MinCrew = 1, MaxCrew = 4 },
	},
	BrokenFleet = {
		Id = "BrokenFleet",
		DisplayName = "The Broken Fleet",
		POIType = "WreckField",
		RegionId = "WreckReach",
		Position = Vector3.new(150, 2, 110),
		DiscoveryRadius = 190,
		ApproachRadius = 60,
		MapVisibility = "AfterSighting",
		DiscoveryKey = "BrokenFleet",
		AtlasXP = 60,
		DepthBand = "Mid",
		Hazards = { "Wreckage", "ShallowRocks" },
		AllowedEvents = { "DistressLight", "FloatingCargo", "MonsterTrail" },
		ExcludedEvents = {},
		Affordances = { "Salvage", "Trap" },
		SoloViable = true,
		CrewScaling = { MinCrew = 1, MaxCrew = 4 },
	},
	LanternHouse = {
		Id = "LanternHouse",
		DisplayName = "The Lantern House",
		POIType = "Lighthouse",
		RegionId = "LanternCoast",
		Position = Vector3.new(-140, 3, 190),
		DiscoveryRadius = 180,
		ApproachRadius = 55,
		MapVisibility = "AfterDiscovery",
		DiscoveryKey = "LanternHouse",
		AtlasXP = 60,
		DepthBand = "Shallow",
		Hazards = { "RockShoal" },
		AllowedEvents = { "FishShoal" },
		ExcludedEvents = { "Monster" },
		Affordances = { "Fishing", "Landmark" },
		SoloViable = true,
		CrewScaling = { MinCrew = 1, MaxCrew = 4 },
	},
	LanternReef = {
		Id = "LanternReef",
		DisplayName = "The Lantern Reef",
		POIType = "Reef",
		RegionId = "LanternCoast",
		SubAreaId = "ShallowShelf",
		Position = Vector3.new(40, 1, 330),
		DiscoveryRadius = 170,
		ApproachRadius = 48,
		MapVisibility = "AfterSighting",
		DiscoveryKey = "LanternReef",
		AtlasXP = 45,
		DepthBand = "Shallow",
		Hazards = { "ReefShelf", "BreakingCrests" },
		AllowedEvents = { "FishShoal", "FloatingCargo" },
		ExcludedEvents = { "Monster" },
		Affordances = { "Fishing", "ReefSurvey", "Sample" },
		ObjectiveHooks = { "ReefSurvey", "UnusualCatch" },
		AssetKeys = { "Surface_ReefColorBreak", "Underwater_ReefShelf" },
		SoloViable = true,
		CrewScaling = { MinCrew = 1, MaxCrew = 4 },
	},
	DrownedAnchorage = {
		Id = "DrownedAnchorage",
		DisplayName = "The Drowned Anchorage",
		POIType = "WreckPocket",
		RegionId = "DeepReach",
		SubAreaId = "AnchoragePocket",
		Position = Vector3.new(330, -2, -120),
		DiscoveryRadius = 165,
		ApproachRadius = 52,
		MapVisibility = "AfterSighting",
		DiscoveryKey = "DrownedAnchorage",
		AtlasXP = 55,
		DepthBand = "Deep",
		Hazards = { "Depth", "LowVisibility", "Current" },
		AllowedEvents = { "DistressLight", "FloatingCargo", "MonsterTrail" },
		ExcludedEvents = {},
		Affordances = { "Salvage", "WreckEvidence", "MonsterClue" },
		ObjectiveHooks = { "WreckEvidence", "MonsterTrail" },
		AssetKeys = { "Surface_AnchorageMarker", "Underwater_WreckDeck" },
		SoloViable = true,
		CrewScaling = { MinCrew = 1, MaxCrew = 4 },
	},
	NeedlePass = {
		Id = "NeedlePass",
		DisplayName = "The Needle Pass",
		POIType = "Passage",
		RegionId = "StormReach",
		SubAreaId = "BasaltStacks",
		Position = Vector3.new(-280, 2, -180),
		DiscoveryRadius = 175,
		ApproachRadius = 56,
		MapVisibility = "AfterSighting",
		DiscoveryKey = "NeedlePass",
		AtlasXP = 50,
		DepthBand = "Mid",
		Hazards = { "Rocks", "CrossCurrent", "BreakingWaves", "NarrowPassage" },
		AllowedEvents = { "FloatingCargo" },
		ExcludedEvents = { "Monster" },
		Affordances = { "StormCrossing", "NavigationChallenge" },
		ObjectiveHooks = { "StormCrossing" },
		AssetKeys = { "Surface_BasaltStacks", "Surface_CrossCurrent" },
		SoloViable = true,
		CrewScaling = { MinCrew = 1, MaxCrew = 4 },
	},
}

local Order = { "StartingTunnel", "BrokenFleet", "LanternHouse", "LanternReef", "DrownedAnchorage", "NeedlePass" }

-- Objective -> chart waypoint binding. Positions are derived from the single
-- authoritative POI manifest (optionally offset) so chart markers never keep
-- a second independent copy of world coordinates.
local ObjectiveWaypoints = {
	WreckEvidence = { POIId = "BrokenFleet", Offset = Vector3.new(18, 0, -14), Radius = 70, WaypointKey = "Waypoint_WreckEvidence" },
	ReefSurvey = { POIId = "LanternReef", Offset = Vector3.new(0, 0, 0), Radius = 60, WaypointKey = "Waypoint_ReefSurvey" },
	StormCrossing = { POIId = "NeedlePass", Offset = Vector3.new(0, 0, 0), Radius = 65, WaypointKey = "Waypoint_StormCrossing" },
	UnusualCatch = { POIId = "LanternReef", Offset = Vector3.new(-24, 0, 22), Radius = 80, WaypointKey = "Waypoint_UnusualCatch" },
	MonsterTrail = { POIId = "DrownedAnchorage", Offset = Vector3.new(0, 0, 0), Radius = 85, WaypointKey = "Waypoint_MonsterTrail" },
	InvestigateDistressSignal = { POIId = "DrownedAnchorage", Offset = Vector3.new(60, 0, 40), Radius = 75, WaypointKey = "Waypoint_InvestigateDistressSignal" },
	RecoverDriftingCargo = { POIId = "LanternHouse", Offset = Vector3.new(46, 0, -28), Radius = 75, WaypointKey = "Waypoint_RecoverDriftingCargo" },
}

for _, place in pairs(POICatalog) do
	if place.Hazards ~= nil then
		table.freeze(place.Hazards)
	end
	if place.AllowedEvents ~= nil then
		table.freeze(place.AllowedEvents)
	end
	if place.ExcludedEvents ~= nil then
		table.freeze(place.ExcludedEvents)
	end
	if place.Affordances ~= nil then
		table.freeze(place.Affordances)
	end
	if place.ObjectiveHooks ~= nil then
		table.freeze(place.ObjectiveHooks)
	end
	if place.AssetKeys ~= nil then
		table.freeze(place.AssetKeys)
	end
	if place.CrewScaling ~= nil then
		table.freeze(place.CrewScaling)
	end
	table.freeze(place)
end
for _, binding in pairs(ObjectiveWaypoints) do
	table.freeze(binding)
end

local Catalog = {}

Catalog.Places = table.freeze(POICatalog)
Catalog.Order = table.freeze(Order)
Catalog.ObjectiveWaypoints = table.freeze(ObjectiveWaypoints)

function Catalog.Get(id: string)
	if type(id) ~= "string" then
		return nil
	end
	return POICatalog[id]
end

function Catalog.IsValidId(id: string): boolean
	return type(id) == "string" and POICatalog[id] ~= nil
end

function Catalog.GetByType(poiType: string): { any }
	local out = {}
	if type(poiType) ~= "string" then
		return out
	end
	for _, id in ipairs(Order) do
		local place = POICatalog[id]
		if place ~= nil and place.POIType == poiType then
			table.insert(out, place)
		end
	end
	return out
end

local function flatDistance(a: any, b: any): number
	if a == nil or b == nil then
		return math.huge
	end
	local dx = (tonumber(a.X) or 0) - (tonumber(b.X) or 0)
	local dz = (tonumber(a.Z) or 0) - (tonumber(b.Z) or 0)
	return math.sqrt(dx * dx + dz * dz)
end

function Catalog.GetNearest(position: any): any?
	if position == nil then
		return nil
	end
	local best = nil
	local bestDistance = math.huge
	for _, id in ipairs(Order) do
		local place = POICatalog[id]
		local distance = flatDistance(position, place.Position)
		if distance < bestDistance then
			best = place
			bestDistance = distance
		end
	end
	return best
end

function Catalog.IsWithinApproach(id: string, position: any, extraRadius: number?): boolean
	local place = Catalog.Get(id)
	if place == nil or position == nil then
		return false
	end
	local radius = place.ApproachRadius + (if type(extraRadius) == "number" and extraRadius == extraRadius then extraRadius else 0)
	return flatDistance(position, place.Position) <= radius
end

function Catalog.IsWithinDiscovery(id: string, position: any, extraRadius: number?): boolean
	local place = Catalog.Get(id)
	if place == nil or position == nil then
		return false
	end
	local radius = place.DiscoveryRadius + (if type(extraRadius) == "number" and extraRadius == extraRadius then extraRadius else 0)
	return flatDistance(position, place.Position) <= radius
end

-- Resolve an objective id to an authoritative waypoint derived from the POI
-- catalogue. Returns a fresh table so callers cannot mutate catalogue data.
function Catalog.GetObjectiveWaypoint(objectiveId: string): any?
	if type(objectiveId) ~= "string" then
		return nil
	end
	local binding = ObjectiveWaypoints[objectiveId]
	if binding == nil then
		return nil
	end
	local place = POICatalog[binding.POIId]
	if place == nil then
		return nil
	end
	local offset = binding.Offset or Vector3.zero
	return {
		ObjectiveId = objectiveId,
		POIId = binding.POIId,
		WaypointKey = binding.WaypointKey,
		Radius = binding.Radius,
		Position = place.Position + offset,
	}
end

function Catalog.ValidateAll(): (boolean, { string })
	local errors = {}
	local seen = {}
	for _, id in ipairs(Order) do
		local place = POICatalog[id]
		if place == nil then
			table.insert(errors, "Missing POI: " .. tostring(id))
		else
			if place.Id ~= id then
				table.insert(errors, "POI key mismatch: " .. tostring(id))
			end
			if type(place.DisplayName) ~= "string" or #place.DisplayName == 0 then
				table.insert(errors, "POI missing DisplayName: " .. tostring(id))
			end
			if type(place.POIType) ~= "string" or #place.POIType == 0 then
				table.insert(errors, "POI missing POIType: " .. tostring(id))
			end
			if place.Position == nil then
				table.insert(errors, "POI missing Position: " .. tostring(id))
			end
			if (tonumber(place.DiscoveryRadius) or 0) <= (tonumber(place.ApproachRadius) or 0) then
				table.insert(errors, "POI radii inverted: " .. tostring(id))
			end
			if (tonumber(place.ApproachRadius) or 0) <= 0 then
				table.insert(errors, "POI ApproachRadius invalid: " .. tostring(id))
			end
			if type(place.MapVisibility) ~= "string" or #place.MapVisibility == 0 then
				table.insert(errors, "POI missing MapVisibility: " .. tostring(id))
			end
			if seen[place.DiscoveryKey or id] then
				table.insert(errors, "POI discovery key duplicated: " .. tostring(id))
			end
			seen[place.DiscoveryKey or id] = true
		end
	end
	for objectiveId, binding in pairs(ObjectiveWaypoints) do
		if POICatalog[binding.POIId] == nil then
			table.insert(errors, "Waypoint binding references unknown POI: " .. tostring(objectiveId))
		end
	end
	return #errors == 0, errors
end

return table.freeze(Catalog)
