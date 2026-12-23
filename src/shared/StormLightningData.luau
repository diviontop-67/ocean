--!strict
--[[
	StormLightningData
	Shared, side-effect-free configuration + math for the authoritative storm
	lightning scheduler (StormLightningServer), the client bolt / flash
	controller (StormLightningClient) and the storm soundscape (StormAudio).

	Physics:
	  Roblox stud -> metre scale is 0.28 m/stud (project convention), speed of
	  sound ~343 m/s (air, 20 C). Thunder travel time = distanceStuds * 0.28
	  / 343 seconds. Client delay is measured from the nearest point on the
	  server-authored lightning polyline (BoltPoints) to the listener.

	Event types:
	  InternalCloudFlash   in-cloud sheet flash; minority in storm
	  DistantCloudToCloud  horizontal discharge between cloud towers
	  RareNearbyStrike     cloud-to-sea hero bolt (now the storm majority);
	                       rendered by StormLightningClient with pooled beams

	No services are touched here; StormLightningServer owns authority and
	StormLightningClient owns presentation. StormWeather keeps rendering its
	own cloud lightning (Workspace StormLightningFlash / StormSheetFlash);
	this system never writes those attributes.
]]

local StormLightningData = {}

export type EventType = "InternalCloudFlash" | "DistantCloudToCloud" | "RareNearbyStrike"
export type ThunderCategory = "close" | "mid" | "distant"
export type PresetKey = "calm" | "overcast" | "storm"

export type ThunderCategorySpec = {
	maxStuds: number, -- upper bound (exclusive) of nearest-point distance
	assetKeys: { string }, -- semantic keys resolved by StormAudio
	baseVolume: number, -- linear gain before intensity / distance trim
	speedMin: number,
	speedMax: number,
	duck: number, -- bed duck depth on onset (0 = none)
}

export type PresetSpec = {
	gapMin: number, -- seconds between main scheduled events
	gapMax: number,
	clusterChance: number, -- 0..1 chance of follow-up cluster events
	clusterGapMin: number,
	clusterGapMax: number,
	weights: { InternalCloudFlash: number, DistantCloudToCloud: number, RareNearbyStrike: number },
	intensityMin: number,
	intensityMax: number,
	rarePerMinuteCap: number, -- sliding 60 s cap for sea strikes; 0 = unlimited
	rareMinSpacing: number, -- seconds between hero bolts
}

export type TypeDistanceSpec = {
	min: number, -- horizontal studs from event centre to nearest end
	max: number,
	yMin: number, -- vertical band of the polyline
	yMax: number,
	pointsMin: number, -- polyline vertex count
	pointsMax: number,
}

export type BranchPayload = {
	Level: number, -- 1 = fork off the main trunk, 2 = terminal fork off a level-1 branch
	Points: { Vector3 },
}

export type LightningEventPayload = {
	EventId: number, -- monotonic per server session; client dedupes
	Seed: number, -- deterministic per-event visual seed
	StartTime: number, -- Workspace:GetServerTimeNow() clock, brief lead included
	Direction: Vector3, -- horizontal unit vector centre -> storm event
	Type: EventType,
	Intensity: number, -- 0..1.5 visual/audio energy
	PulseCount: number, -- 1..3 flicker pulses
	ThunderDelay: number, -- server fallback delay (seconds, from event centre)
	DistanceStuds: number, -- representative horizontal distance
	BoltPoints: { Vector3 }?, -- main polyline (2..MAX_BOLT_POINTS vertices)
	WidthProfile: { number }?, -- per-vertex core width multipliers (0.25..1.9)
	Branches: { BranchPayload }?, -- 3 level-1 forks + optional level-2 terminal fork (up to MAX_BOLT_BRANCHES)
	Visible: boolean, -- true for rendered bolts (cloud-to-sea or cloud-to-cloud)
}

-- ---------------------------------------------------------------------------
-- Constants
-- ---------------------------------------------------------------------------

StormLightningData.STUD_TO_METERS = 0.28
StormLightningData.SPEED_OF_SOUND = 343 -- m/s
StormLightningData.MIN_THUNDER_DELAY = 0.04
StormLightningData.MAX_THUNDER_DELAY = 14.0
StormLightningData.DEFAULT_PRESET = "storm" :: PresetKey

StormLightningData.MAX_BOLT_POINTS = 16
StormLightningData.MIN_BOLT_POINTS = 2
StormLightningData.MAX_BOLT_BRANCHES = 4 -- 3 level-1 forks + 1 optional level-2 terminal fork
StormLightningData.MAX_BRANCH_LEVEL = 2
StormLightningData.MAX_BRANCH_POINTS = 8
StormLightningData.MIN_BRANCH_POINTS = 2
StormLightningData.MAX_PULSES = 3
StormLightningData.MAX_EVENT_ID_HISTORY = 64
StormLightningData.MAX_SERVER_RATE_PER_MINUTE = 48 -- hard broadcast ceiling
StormLightningData.MIN_BROADCAST_SPACING = 0.35 -- seconds
StormLightningData.START_LEAD_MIN = 0.12 -- seconds of server lead before StartTime
StormLightningData.START_LEAD_MAX = 0.24

StormLightningData.THUNDER_CLOSE_MAX_STUDS = 700
StormLightningData.THUNDER_MID_MAX_STUDS = 1800

StormLightningData.THUNDER_CATEGORIES = {
	close = {
		maxStuds = StormLightningData.THUNDER_CLOSE_MAX_STUDS,
		assetKeys = { "thunder_close_1", "thunder_close_2" },
		baseVolume = 1.0,
		speedMin = 0.96,
		speedMax = 1.05,
		duck = 1.0,
	},
	mid = {
		maxStuds = StormLightningData.THUNDER_MID_MAX_STUDS,
		assetKeys = { "thunder_mid_1", "thunder_mid_2" },
		baseVolume = 0.86,
		speedMin = 0.92,
		speedMax = 1.03,
		duck = 0.45,
	},
	distant = {
		maxStuds = math.huge,
		assetKeys = { "thunder_far_1", "thunder_far_2", "thunder_far_3" },
		baseVolume = 0.68,
		speedMin = 0.86,
		speedMax = 1.04,
		duck = 0.0,
	},
} :: { [string]: ThunderCategorySpec }

-- Scheduler table per weather preset key. storm is the default (stormy).
StormLightningData.PRESETS = {
	calm = {
		gapMin = 42,
		gapMax = 95,
		clusterChance = 0,
		clusterGapMin = 0,
		clusterGapMax = 0,
		weights = { InternalCloudFlash = 0.35, DistantCloudToCloud = 0.65, RareNearbyStrike = 0 },
		intensityMin = 0.30,
		intensityMax = 0.55,
		rarePerMinuteCap = 0,
		rareMinSpacing = 30,
	},
	overcast = {
		gapMin = 14,
		gapMax = 34,
		clusterChance = 0.14,
		clusterGapMin = 1.2,
		clusterGapMax = 4.0,
		weights = { InternalCloudFlash = 0.74, DistantCloudToCloud = 0.26, RareNearbyStrike = 0 },
		intensityMin = 0.40,
		intensityMax = 0.75,
		rarePerMinuteCap = 0,
		rareMinSpacing = 30,
	},
	storm = {
		gapMin = 8.0,
		gapMax = 16.0,
		clusterChance = 0.34,
		clusterGapMin = 0.9,
		clusterGapMax = 2.5,
		-- Storm event mix: 50% cloud-to-sea bolts (regular, visible strikes),
		-- 24% distant cloud-to-cloud and 26% internal cloud flashes. Gaps are
		-- 8-16 s so visible ground strikes feel special, never a strobe.
		weights = { InternalCloudFlash = 0.26, DistantCloudToCloud = 0.24, RareNearbyStrike = 0.50 },
		intensityMin = 0.72,
		intensityMax = 1.0,
		rarePerMinuteCap = 0,
		rareMinSpacing = 1.5,
	},
} :: { [string]: PresetSpec }

-- Polyline generation ranges per event type (studs). yMin/yMax are absolute
-- altitude bands relative to sea level (y = 0).
StormLightningData.TYPE_DISTANCE = {
	InternalCloudFlash = { min = 280, max = 950, yMin = 220, yMax = 380, pointsMin = 4, pointsMax = 6 },
	DistantCloudToCloud = { min = 380, max = 1300, yMin = 240, yMax = 460, pointsMin = 5, pointsMax = 7 },
	-- Hero bolts start at the cloud base (y ~380-540) and descend to the sea
	-- surface (y ~0.5) 280-680 studs from the event centre.
	RareNearbyStrike = { min = 280, max = 680, yMin = 380, yMax = 540, pointsMin = 7, pointsMax = 10 },
} :: { [string]: TypeDistanceSpec }

StormLightningData.VALID_TYPES = {
	InternalCloudFlash = true,
	DistantCloudToCloud = true,
	RareNearbyStrike = true,
}

-- EventType aliases accepted from older/alternate producers.
local TYPE_ALIASES: { [string]: EventType } = {
	InternalCloudFlash = "InternalCloudFlash",
	Internal = "InternalCloudFlash",
	Sheet = "InternalCloudFlash",
	DistantCloudToCloud = "DistantCloudToCloud",
	CloudToCloud = "DistantCloudToCloud",
	RareNearbyStrike = "RareNearbyStrike",
	VisibleBolt = "RareNearbyStrike",
	NearBolt = "RareNearbyStrike",
}

-- ---------------------------------------------------------------------------
-- Preset helpers
-- ---------------------------------------------------------------------------

function StormLightningData.resolvePreset(name: any): string
	if type(name) ~= "string" then
		return StormLightningData.DEFAULT_PRESET :: string
	end
	local lower = string.lower(name)
	if lower == "calm" then
		return "calm"
	elseif lower == "normal" or lower == "overcast" then
		return "overcast"
	elseif lower == "storm" or lower == "stormy" then
		return "storm"
	end
	return StormLightningData.DEFAULT_PRESET :: string
end

function StormLightningData.getPresetSpec(name: any): PresetSpec
	local key = StormLightningData.resolvePreset(name)
	return StormLightningData.PRESETS[key]
end

-- Weighted choice among the three event types for a preset. `roll` is a
-- number in [0, 1) from a deterministic Random instance.
function StormLightningData.pickEventType(spec: PresetSpec, roll: number): EventType
	local w = spec.weights
	local rare = math.max(0, w.RareNearbyStrike or 0)
	local c2c = math.max(0, w.DistantCloudToCloud or 0)
	local internal = math.max(0, w.InternalCloudFlash or 0)
	local total = rare + c2c + internal
	if total <= 0 then
		return "InternalCloudFlash"
	end
	local r = math.clamp(roll, 0, 0.999999) * total
	if r < internal then
		return "InternalCloudFlash"
	elseif r < internal + c2c then
		return "DistantCloudToCloud"
	end
	return "RareNearbyStrike"
end

-- ---------------------------------------------------------------------------
-- Thunder timing physics
-- ---------------------------------------------------------------------------

function StormLightningData.computeThunderDelay(distanceStuds: number): number
	if type(distanceStuds) ~= "number" or distanceStuds ~= distanceStuds then
		return StormLightningData.MIN_THUNDER_DELAY
	end
	local d = math.max(distanceStuds, 0)
	local seconds = (d * StormLightningData.STUD_TO_METERS) / StormLightningData.SPEED_OF_SOUND
	return math.clamp(seconds, StormLightningData.MIN_THUNDER_DELAY, StormLightningData.MAX_THUNDER_DELAY)
end

function StormLightningData.classifyThunder(distanceStuds: number): ThunderCategory
	if distanceStuds < StormLightningData.THUNDER_CLOSE_MAX_STUDS then
		return "close"
	elseif distanceStuds < StormLightningData.THUNDER_MID_MAX_STUDS then
		return "mid"
	end
	return "distant"
end

-- Closest point on segment AB to point P (Ericson, Real-Time Collision Detection).
-- Returns distance and the closest point on the segment.
function StormLightningData.pointToSegmentDistance(p: Vector3, a: Vector3, b: Vector3): (number, Vector3)
	local ab = b - a
	local denom = ab:Dot(ab)
	local t = 0
	if denom > 1e-8 then
		t = math.clamp((p - a):Dot(ab) / denom, 0, 1)
	end
	local closest = a + ab * t
	return (p - closest).Magnitude, closest
end

-- Closest point on a polyline to `p`. Returns distance, world-space closest
-- point and the 1-based segment index. For a single point the point is used.
function StormLightningData.closestPointOnPolyline(points: { Vector3 }, p: Vector3): (number, Vector3, number)
	local count = #points
	if count == 0 then
		return math.huge, p, 0
	end
	if count == 1 then
		local only = points[1]
		return (p - only).Magnitude, only, 0
	end
	local bestDist = math.huge
	local bestPoint = points[1]
	local bestIndex = 1
	for i = 1, count - 1 do
		local a = points[i]
		local b = points[i + 1]
		local dist, closest = StormLightningData.pointToSegmentDistance(p, a, b)
		if dist < bestDist then
			bestDist = dist
			bestPoint = closest
			bestIndex = i
		end
	end
	return bestDist, bestPoint, bestIndex
end

function StormLightningData.polylineLength(points: { Vector3 }): number
	local total = 0
	for i = 1, #points - 1 do
		total += (points[i + 1] - points[i]).Magnitude
	end
	return total
end

-- Delay used by the server as payload.ThunderDelay (representative distance
-- from the event centre / sea-level origin to the polyline). Clients recompute
-- from their own listener position against BoltPoints.
function StormLightningData.serverThunderDelay(points: { Vector3 }, referencePoint: Vector3): number
	if #points == 0 then
		return StormLightningData.MIN_THUNDER_DELAY
	end
	local dist = 0
	if #points == 1 then
		dist = (points[1] - referencePoint).Magnitude
	else
		local d = StormLightningData.closestPointOnPolyline(points, referencePoint)
		dist = d
	end
	return StormLightningData.computeThunderDelay(dist)
end

-- ---------------------------------------------------------------------------
-- Payload validation (client-side defence)
-- ---------------------------------------------------------------------------

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- Validate + normalise a payload received from RemoteEvent. Returns nil for
-- malformed events so the client never errors on hostile/garbled data.
function StormLightningData.sanitizePayload(raw: any): LightningEventPayload?
	if type(raw) ~= "table" then
		return nil
	end
	local rawType = raw.Type
	if type(rawType) ~= "string" then
		return nil
	end
	local resolvedType: EventType? = TYPE_ALIASES[rawType]
	if resolvedType == nil then
		return nil
	end

	local eventId: number
	if isFiniteNumber(raw.EventId) then
		eventId = raw.EventId
	elseif isFiniteNumber(raw.Seed) then
		-- Accept Seed-based events from alternate producers.
		eventId = raw.Seed
	else
		return nil
	end

	local startTime: number
	if isFiniteNumber(raw.StartTime) then
		startTime = raw.StartTime
	elseif isFiniteNumber(raw.Time) then
		startTime = raw.Time
	else
		return nil
	end

	local dir = raw.Direction
	local direction: Vector3
	if typeof(dir) == "Vector3" then
		local flat = Vector3.new(dir.X, 0, dir.Z)
		if flat.Magnitude > 0.001 then
			direction = flat.Unit
		else
			direction = Vector3.new(0, 0, -1)
		end
	elseif isFiniteNumber(raw.Azimuth) then
		direction = Vector3.new(math.cos(raw.Azimuth), 0, math.sin(raw.Azimuth))
	else
		direction = Vector3.new(0, 0, -1)
	end

	local intensity = 0.7
	if isFiniteNumber(raw.Intensity) then
		intensity = math.clamp(raw.Intensity, 0.05, 1.5)
	end

	local pulseCount = 1
	if isFiniteNumber(raw.PulseCount) then
		pulseCount = math.clamp(math.floor(raw.PulseCount + 0.5), 1, StormLightningData.MAX_PULSES)
	end

	local distanceStuds = 1200
	if isFiniteNumber(raw.DistanceStuds) then
		distanceStuds = math.clamp(raw.DistanceStuds, 0, 20000)
	elseif isFiniteNumber(raw.Distance) then
		distanceStuds = math.clamp(raw.Distance, 0, 20000)
	end

	local thunderDelay = StormLightningData.computeThunderDelay(distanceStuds)
	if isFiniteNumber(raw.ThunderDelay) then
		local supplied = raw.ThunderDelay
		if supplied >= StormLightningData.MIN_THUNDER_DELAY and supplied <= StormLightningData.MAX_THUNDER_DELAY then
			thunderDelay = supplied
		end
	end

	-- BoltPoints polyline: array of Vector3, clamped to MAX_BOLT_POINTS.
	local boltPoints: { Vector3 }? = nil
	local rawPoints = raw.BoltPoints
	if type(rawPoints) == "table" then
		local count = #rawPoints
		if count >= StormLightningData.MIN_BOLT_POINTS then
			local cleaned: { Vector3 } = {}
			for i = 1, math.min(count, StormLightningData.MAX_BOLT_POINTS) do
				local pt = rawPoints[i]
				if typeof(pt) == "Vector3" then
					local x, y, z = pt.X, pt.Y, pt.Z
					if isFiniteNumber(x) and isFiniteNumber(y) and isFiniteNumber(z) then
						table.insert(cleaned, Vector3.new(math.clamp(x, -50000, 50000), math.clamp(y, -500, 5000), math.clamp(z, -50000, 50000)))
					end
				end
			end
			if #cleaned >= StormLightningData.MIN_BOLT_POINTS then
				boltPoints = cleaned
			end
		end
	end

	local widthProfile: { number }? = nil
	local rawProfile = raw.WidthProfile
	if type(rawProfile) == "table" and #rawProfile >= 2 then
		local cleaned: { number } = {}
		for i = 1, math.min(#rawProfile, StormLightningData.MAX_BOLT_POINTS) do
			local v = rawProfile[i]
			if isFiniteNumber(v) then
				table.insert(cleaned, math.clamp(v, 0.2, 2.2))
			end
		end
		if #cleaned >= 2 then
			widthProfile = cleaned
		end
	end

	local branches: { BranchPayload }? = nil
	local rawBranches = raw.Branches
	if type(rawBranches) == "table" then
		local outBranches: { BranchPayload } = {}
		for b = 1, math.min(#rawBranches, StormLightningData.MAX_BOLT_BRANCHES) do
			local rawBranch = rawBranches[b]
			if type(rawBranch) == "table" then
				-- Accept both legacy raw point arrays (level 1) and
				-- { Level = 1 | 2, Points = { Vector3 } } entries.
				local level = 1
				local rawPoints: any = rawBranch
				if type(rawBranch.Points) == "table" then
					rawPoints = rawBranch.Points
					if isFiniteNumber(rawBranch.Level) then
						level = math.clamp(math.floor(rawBranch.Level + 0.5), 1, StormLightningData.MAX_BRANCH_LEVEL)
					end
				end
				if type(rawPoints) == "table" and #rawPoints >= StormLightningData.MIN_BRANCH_POINTS then
					local cleaned: { Vector3 } = {}
					for i = 1, math.min(#rawPoints, StormLightningData.MAX_BRANCH_POINTS) do
						local pt = rawPoints[i]
						if typeof(pt) == "Vector3" then
							local x, y, z = pt.X, pt.Y, pt.Z
							if isFiniteNumber(x) and isFiniteNumber(y) and isFiniteNumber(z) then
								table.insert(cleaned, Vector3.new(math.clamp(x, -50000, 50000), math.clamp(y, -500, 5000), math.clamp(z, -50000, 50000)))
							end
						end
					end
					if #cleaned >= StormLightningData.MIN_BRANCH_POINTS then
						table.insert(outBranches, { Level = level, Points = cleaned })
					end
				end
			end
		end
		if #outBranches > 0 then
			branches = outBranches
		end
	end

	local seed = 0
	if isFiniteNumber(raw.Seed) then
		seed = math.floor(raw.Seed)
	end

	local visible = resolvedType == "RareNearbyStrike" or resolvedType == "DistantCloudToCloud"

	return ({
		EventId = math.floor(eventId),
		Seed = seed,
		StartTime = startTime,
		Direction = direction,
		Type = resolvedType,
		Intensity = intensity,
		PulseCount = pulseCount,
		ThunderDelay = thunderDelay,
		DistanceStuds = distanceStuds,
		BoltPoints = boltPoints,
		WidthProfile = widthProfile,
		Branches = branches,
		Visible = visible,
	} :: LightningEventPayload)
end

return StormLightningData
