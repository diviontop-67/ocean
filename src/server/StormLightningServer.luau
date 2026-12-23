--!nonstrict
--[[
	StormLightningServer
	Authoritative storm lightning scheduler (server Script).

	Responsibilities (this slice):
	  - Seeded, deterministic variable-interval lightning events per preset:
	      storm (default): base gap 3.0-7.5 s, occasional clusters, 54% visible
	                       cloud-to-sea bolts (no per-minute sea-strike cap)
	      overcast:        14-34 s, sparse clusters, no sea strikes
	      calm:            42-95 s, faint distant discharges, no sea strikes
	  - Event mix: RareNearbyStrike (cloud-to-sea hero bolt; storm majority),
	    DistantCloudToCloud (cloud-to-cloud), InternalCloudFlash (in-cloud sheet).
	  - Each event builds a world-space BoltPoints polyline used by clients for
	    closest-point thunder timing and (for RareNearbyStrike) pooled beam
	    rendering. A ServerTime StartTime with a short lead lets clients line
	    up visuals and thunder across the network.
	  - Broadcasts ONE concise payload via ReplicatedStorage.StormLightningEvent
	    (no per-frame CFrame / lighting / sound replication).
	  - Optional preset hooks: ReplicatedStorage.StormOceanPreset (server
	    RemoteEvent used by the existing ocean preset relay) and Workspace /
	    ReplicatedStorage attribute "StormOceanPreset". Workspace attribute
	    "StormLightningEnabled" = false pauses scheduling.

	StormWeather keeps rendering its own cloud lightning; this script never
	writes StormLightningFlash / StormSheetFlash.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local shared = ReplicatedStorage:WaitForChild("OceanShared", 30)
if shared == nil then
	warn("[StormLightningServer] OceanShared missing; lightning scheduler disabled")
	return
end
local okData, Data = pcall(require, shared:WaitForChild("StormLightningData", 10))
if not okData or Data == nil then
	warn("[StormLightningServer] StormLightningData missing; lightning scheduler disabled: " .. tostring(Data))
	return
end

local DEFAULT_SEED = 20261221
local BASE_SEED = DEFAULT_SEED
do
	local attr = script:GetAttribute("Seed")
	if type(attr) == "number" and attr == attr then
		BASE_SEED = math.floor(attr)
	end
end

local rng = Random.new(BASE_SEED)
local sessionSeed = rng:NextInteger(1, 1000000000)

-- Remotes ---------------------------------------------------------------------
local function ensureRemote(parent: Instance, className: string, name: string): (Instance, boolean)
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing.ClassName == className then
		return existing, false
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local inst = Instance.new(className)
	inst.Name = name
	inst.Parent = parent
	return inst, true
end

local eventRemote, createdRemote = ensureRemote(ReplicatedStorage, "RemoteEvent", "StormLightningEvent")
local viewRemote, createdViewRemote = ensureRemote(ReplicatedStorage, "RemoteEvent", "StormLightningView")

-- State -----------------------------------------------------------------------
local currentPreset = Data.DEFAULT_PRESET :: string
local eventCounter = 0
local mainDue = 0 -- absolute server time of next main event
local clusterQueue: { number } = {}
local rareTimes: { number } = {}
local broadcastTimes: { number } = {}
local lastBroadcastAt = -100
local stopped = false
local connections: { RBXScriptConnection } = {}
local viewDirections: { [Player]: Vector3 } = {}

local function log(msg: string): ()
	print("[StormLightningServer] " .. msg)
end

local connectionsList = connections
local function bind(signal: RBXScriptSignal, fn: (...any) -> ()): ()
	table.insert(connectionsList, signal:Connect(fn))
end

-- [LIGHTNING_GAP_PURE_BEGIN]
-- Pure gap helpers (no game services / RNG state) shared with
-- tests/test_lightning_multiplier.luau. Multiplier semantics: a higher
-- frequency multiplier shortens ONLY the main event gap; cluster gaps and
-- global rate limits stay untouched.
local StormLightningGap = {}

local MULTIPLIER_MIN = 0.5
local MULTIPLIER_MAX = 1.5

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function StormLightningGap.sanitizeMultiplier(value: any): number
	if not isFiniteNumber(value) then
		return 1
	end
	return math.clamp(value, MULTIPLIER_MIN, MULTIPLIER_MAX)
end

function StormLightningGap.scaleMainGapSeconds(gapSeconds: number, multiplier: any, minSpacing: number): number
	local m = StormLightningGap.sanitizeMultiplier(multiplier)
	local gap = if isFiniteNumber(gapSeconds) then math.max(gapSeconds, 0) else 0
	local floor = if isFiniteNumber(minSpacing) then math.max(minSpacing, 0) else 0
	return math.max(gap / m, floor)
end
-- [LIGHTNING_GAP_PURE_END]

local function currentFrequencyMultiplier(): number
	return StormLightningGap.sanitizeMultiplier(Workspace:GetAttribute("StormLightningFrequencyMultiplier"))
end

-- Deterministic schedule ------------------------------------------------------
local function nextGapSeconds(isCluster: boolean): number
	local spec = Data.getPresetSpec(currentPreset)
	if isCluster then
		-- Cluster cadence is never scaled by the storm frequency multiplier.
		return rng:NextNumber(spec.clusterGapMin, spec.clusterGapMax)
	end
	local baseGap = rng:NextNumber(spec.gapMin, spec.gapMax)
	return StormLightningGap.scaleMainGapSeconds(baseGap, currentFrequencyMultiplier(), Data.MIN_BROADCAST_SPACING)
end

local function resetScheduleSoon(delaySeconds: number): ()
	local now = Workspace:GetServerTimeNow()
	mainDue = math.min(mainDue, now + delaySeconds)
	-- drop clusters that are unrealistically far in the future after a preset change
	for i = #clusterQueue, 1, -1 do
		if clusterQueue[i] > now + 8 then
			table.remove(clusterQueue, i)
		end
	end
end

local function setPreset(name: any, reason: string): ()
	if type(name) ~= "string" then
		return
	end
	local resolved = Data.resolvePreset(name)
	if resolved == currentPreset then
		return
	end
	currentPreset = resolved
	Workspace:SetAttribute("StormLightningPreset", currentPreset)
	log("preset -> " .. currentPreset .. " (" .. reason .. ")")
	-- Faster preset (e.g. calm -> storm) should not wait out the old long gap.
	resetScheduleSoon(math.max(1.2, rng:NextNumber(1.5, 3.0)))
end

-- Preferred view direction (flat) so visible bolts spawn where players look.
local function preferredViewDirection(): Vector3?
	local sumX, sumZ, count = 0, 0, 0
	for player, dir in pairs(viewDirections) do
		if player.Parent ~= nil and dir.Magnitude > 0.5 then
			sumX += dir.X
			sumZ += dir.Z
			count += 1
		end
	end
	if count > 0 then
		local flat = Vector3.new(sumX / count, 0, sumZ / count)
		if flat.Magnitude > 0.05 then
			return flat.Unit
		end
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
		if root ~= nil and root:IsA("BasePart") then
			local look = root.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude > 0.05 then
				return flat.Unit
			end
		end
	end
	return nil
end

-- Event centre: average player position on the sea plane so "nearby" hero
-- bolts land near the players without per-player replication.
local function computeEventCentre(): Vector3
	local sumX, sumZ, count = 0, 0, 0
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
		if root ~= nil and root:IsA("BasePart") then
			local p = root.Position
			if p.X == p.X and p.Z == p.Z and math.abs(p.X) < 8000 and math.abs(p.Z) < 8000 then
				sumX += p.X
				sumZ += p.Z
				count += 1
			end
		end
	end
	if count == 0 then
		return Vector3.new(0, 0, 0)
	end
	return Vector3.new(sumX / count, 0, sumZ / count)
end

-- Polyline builders (deterministic via rng, vertex count bounded by
-- Data.MAX_BOLT_POINTS so client pools never overflow).
local function buildOrganicPath(
	startPoint: Vector3,
	endPoint: Vector3,
	pointCount: number,
	perp: Vector3,
	along: Vector3,
	amplitude: number,
	taperPower: number
): { Vector3 }
	-- Irregular random-walk channel: occasional direction reversals and small
	-- within-channel jitter, never strict alternation. High point counts read as
	-- torn plasma filaments instead of a single zig-zag polyline. Each step is
	-- clamped so kink reversals can never produce a huge geometric jump.
	local points: { Vector3 } = { startPoint }
	local segments = math.max(pointCount - 1, 1)
	local segLength = (endPoint - startPoint).Magnitude / segments
	local maxStep = segLength * 1.9 + amplitude * 0.9
	local drift = rng:NextNumber(-1, 1) * amplitude
	for i = 1, segments - 1 do
		local f = i / segments
		local base = startPoint:Lerp(endPoint, f)
		local taper = (1 - f) ^ taperPower + 0.28
		if rng:NextNumber() < 0.48 then
			drift = rng:NextNumber(-1, 1) * amplitude * rng:NextNumber(0.5, 1.25)
		end
		local lateral = math.clamp((drift * 0.58 + rng:NextNumber(-1, 1) * amplitude * 0.72) * taper, -amplitude * 2.2, amplitude * 2.2)
		local forward = amplitude * rng:NextNumber(-0.30, 0.30) * taper
		local vertical = amplitude * rng:NextNumber(-0.24, 0.24) * taper
		local candidate = base + perp * lateral + along * forward + Vector3.new(0, vertical, 0)
		local prev = points[#points]
		local delta = candidate - prev
		if delta.Magnitude > maxStep then
			candidate = prev + delta.Unit * maxStep
		end
		table.insert(points, candidate)
	end
	table.insert(points, endPoint)
	return points
end

local function buildWidthProfile(pointCount: number): { number }
	local widths: { number } = {}
	for i = 1, pointCount do
		local f = (i - 1) / math.max(pointCount - 1, 1)
		local taper = 1 - 0.68 * f
		local knot = if rng:NextNumber() < 0.30 then rng:NextNumber(1.16, 1.58) else rng:NextNumber(0.62, 1.12)
		widths[i] = math.clamp(taper * knot, 0.25, 1.9)
	end
	widths[1] = rng:NextNumber(0.95, 1.15)
	widths[pointCount] = rng:NextNumber(0.30, 0.46)
	return widths
end

local function buildBranches(
	mainPoints: { Vector3 },
	eventType: string,
	spec: any
): { any }
	local branches: { any } = {}
	local isRare = eventType == "RareNearbyStrike"
	local n = #mainPoints
	if n < 4 then
		return branches
	end
	-- 3 level-1 forks at irregular, asymmetric trunk positions (never even spacing).
	local l1Count = math.min(3, Data.MAX_BOLT_BRANCHES)
	local fracs = { 0.18, 0.45, 0.70 }
	local used: { [number]: boolean } = {}
	local l1Info: { any } = {}
	for b = 1, l1Count do
		local frac = fracs[b] + rng:NextNumber(-0.07, 0.07)
		local startIdx = math.floor(n * frac) + rng:NextInteger(-1, 1)
		startIdx = math.clamp(startIdx, 2, n - 2)
		if used[startIdx] then
			startIdx = math.clamp(startIdx + rng:NextInteger(2, 3), 2, n - 2)
		end
		used[startIdx] = true
		local parent = mainPoints[startIdx]
		local parentDir = mainPoints[startIdx + 1] - parent
		if parentDir.Magnitude < 0.1 then
			parentDir = Vector3.new(0, -1, 0)
		else
			parentDir = parentDir.Unit
		end
		local flat = Vector3.new(parentDir.X, 0, parentDir.Z)
		if flat.Magnitude < 0.05 then
			flat = Vector3.new(1, 0, 0)
		else
			flat = flat.Unit
		end
		local perp = Vector3.new(-flat.Z, 0, flat.X)
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local spread = rng:NextNumber(0.8, 1.55)
		local drop = rng:NextNumber(0.10, 0.55)
		local dir = (parentDir * 0.55 + perp * side * spread + Vector3.new(0, -drop, 0)).Unit
		local length = (if isRare then rng:NextNumber(75, 150) else rng:NextNumber(70, 150)) * (1 - 0.10 * (b - 1))
		local endpoint = parent + dir * length
		if not isRare then
			local yLo = (spec.yMin or -60) - 60
			local yHi = (spec.yMax or 160) + 60
			endpoint = Vector3.new(endpoint.X, math.clamp(endpoint.Y, yLo, yHi), endpoint.Z)
		else
			endpoint = Vector3.new(endpoint.X, math.max(endpoint.Y, 1.2), endpoint.Z)
		end
		local branchPerp = dir:Cross(Vector3.new(0, 1, 0))
		if branchPerp.Magnitude < 0.05 then
			branchPerp = perp
		else
			branchPerp = branchPerp.Unit
		end
		local branchPoints = buildOrganicPath(
			parent,
			endpoint,
			Data.MAX_BRANCH_POINTS,
			branchPerp,
			dir,
			if isRare then 7.5 else 9.0,
			if isRare then 0.8 else 0.5
		)
		table.insert(branches, { Level = 1, Points = branchPoints })
		l1Info[b] = { points = branchPoints, length = length }
	end
	-- Optional level-2 terminal fork: short (25-45% of its parent), spawned
	-- from an interior node on branch 1, rendered thinner by the client.
	local parentInfo = l1Info[1]
	if parentInfo ~= nil and #branches < Data.MAX_BOLT_BRANCHES then
		local chance = if isRare then 0.70 else 0.45
		if rng:NextNumber() < chance then
			local pPts = parentInfo.points
			local idx = math.floor(#pPts * rng:NextNumber(0.35, 0.62)) + rng:NextInteger(-1, 1)
			idx = math.clamp(idx, 2, #pPts - 2)
			local pPos = pPts[idx]
			local pDir = pPts[idx + 1] - pPos
			if pDir.Magnitude < 0.1 then
				pDir = Vector3.new(0, -1, 0)
			else
				pDir = pDir.Unit
			end
			local flat = Vector3.new(pDir.X, 0, pDir.Z)
			if flat.Magnitude < 0.05 then
				flat = Vector3.new(1, 0, 0)
			else
				flat = flat.Unit
			end
			local perp2 = Vector3.new(-flat.Z, 0, flat.X)
			local side2 = if rng:NextNumber() < 0.5 then -1 else 1
			local dir2 = (pDir * 0.6 + perp2 * side2 * rng:NextNumber(0.75, 1.5) + Vector3.new(0, -rng:NextNumber(0.10, 0.5), 0)).Unit
			local len2 = parentInfo.length * rng:NextNumber(0.25, 0.45)
			local endpoint2 = pPos + dir2 * len2
			if not isRare then
				local yLo = (spec.yMin or -60) - 60
				local yHi = (spec.yMax or 160) + 60
				endpoint2 = Vector3.new(endpoint2.X, math.clamp(endpoint2.Y, yLo, yHi), endpoint2.Z)
			else
				endpoint2 = Vector3.new(endpoint2.X, math.max(endpoint2.Y, 1.2), endpoint2.Z)
			end
			local bPerp2 = dir2:Cross(Vector3.new(0, 1, 0))
			if bPerp2.Magnitude < 0.05 then
				bPerp2 = perp2
			else
				bPerp2 = bPerp2.Unit
			end
			local pts2 = buildOrganicPath(
				pPos,
				endpoint2,
				math.min(6, Data.MAX_BRANCH_POINTS),
				bPerp2,
				dir2,
				if isRare then 5.0 else 6.0,
				0.7
			)
			table.insert(branches, { Level = 2, Points = pts2 })
		end
	end
	return branches
end

local function buildPolyline(eventType: string, centre: Vector3, direction: Vector3, distanceStuds: number): { Vector3 }
	local spec = Data.TYPE_DISTANCE[eventType] or Data.TYPE_DISTANCE.InternalCloudFlash
	local perp = Vector3.new(-direction.Z, 0, direction.X)
	local pointCount = if eventType == "InternalCloudFlash" then rng:NextInteger(spec.pointsMin, spec.pointsMax) else Data.MAX_BOLT_POINTS
	pointCount = math.clamp(pointCount, Data.MIN_BOLT_POINTS, Data.MAX_BOLT_POINTS)

	if eventType == "RareNearbyStrike" then
		-- Cloud-to-sea bolt: cloud base high, slanting down to the sea surface.
		local target = Vector3.new(centre.X + direction.X * distanceStuds, 0.5, centre.Z + direction.Z * distanceStuds)
		local cloudStartRadius = distanceStuds + rng:NextNumber(-70, 90)
		local cloudBaseY = rng:NextNumber(spec.yMin, spec.yMax)
		local cloudStart = Vector3.new(
			centre.X + direction.X * cloudStartRadius + perp.X * rng:NextNumber(-42, 42),
			cloudBaseY,
			centre.Z + direction.Z * cloudStartRadius + perp.Z * rng:NextNumber(-42, 42)
		)
		local points = buildOrganicPath(cloudStart, target, pointCount, perp, direction, 12.0, 1.0)
		points[1] = cloudStart
		points[#points] = target
		return points
	elseif eventType == "DistantCloudToCloud" then
		-- High horizontal discharge between cloud towers far from the centre.
		local midX = centre.X + direction.X * distanceStuds
		local midZ = centre.Z + direction.Z * distanceStuds
		local midY = rng:NextNumber(spec.yMin, spec.yMax)
		local spanAngle = rng:NextNumber(0.35, 1.15) * (if rng:NextNumber() < 0.5 then 1 else -1)
		local spanDir = Vector3.new(
			direction.X * math.cos(spanAngle) - direction.Z * math.sin(spanAngle),
			0,
			direction.X * math.sin(spanAngle) + direction.Z * math.cos(spanAngle)
		)
		local span = rng:NextNumber(200, 560)
		local drop = rng:NextNumber(-90, 90)
		local a = Vector3.new(midX - spanDir.X * span * 0.5, midY + drop * 0.5, midZ - spanDir.Z * span * 0.5)
		local b = Vector3.new(midX + spanDir.X * span * 0.5, midY - drop * 0.5, midZ + spanDir.Z * span * 0.5)
		local spanPerp = Vector3.new(-spanDir.Z, 0, spanDir.X)
		local points = buildOrganicPath(a, b, pointCount, spanPerp, spanDir, 26.0, 0.34)
		-- keep every vertex inside the cloud altitude band
		for i = 1, #points do
			local p = points[i]
			points[i] = Vector3.new(p.X, math.clamp(p.Y, spec.yMin - 60, spec.yMax + 60), p.Z)
		end
		return points
	else
		-- InternalCloudFlash: short hidden sheet discharge inside the canopy.
		local midX = centre.X + direction.X * distanceStuds
		local midZ = centre.Z + direction.Z * distanceStuds
		local midY = rng:NextNumber(spec.yMin, spec.yMax)
		local spanAngle = rng:NextNumber(0.4, 1.2) * (if rng:NextNumber() < 0.5 then 1 else -1)
		local spanDir = Vector3.new(
			direction.X * math.cos(spanAngle) - direction.Z * math.sin(spanAngle),
			0,
			direction.X * math.sin(spanAngle) + direction.Z * math.cos(spanAngle)
		)
		local span = rng:NextNumber(160, 480)
		local drop = rng:NextNumber(-60, 70)
		local a = Vector3.new(midX - spanDir.X * span * 0.5, midY + drop * 0.5, midZ - spanDir.Z * span * 0.5)
		local b = Vector3.new(midX + spanDir.X * span * 0.5, midY - drop * 0.5, midZ + spanDir.Z * span * 0.5)
		local spanPerp = Vector3.new(-spanDir.Z, 0, spanDir.X)
		local points = buildOrganicPath(a, b, pointCount, spanPerp, spanDir, 16.0, 0.35)
		for i = 1, #points do
			local p = points[i]
			points[i] = Vector3.new(p.X, math.clamp(p.Y, spec.yMin - 40, spec.yMax + 40), p.Z)
		end
		return points
	end
end

local function pruneTimes(list: { number }, now: number, windowSeconds: number): ()
	for i = #list, 1, -1 do
		if now - list[i] > windowSeconds then
			table.remove(list, i)
		end
	end
end

local function chooseEventType(isCluster: boolean, centre: Vector3, now: number): (string, number)
	local spec = Data.getPresetSpec(currentPreset)
	local roll = rng:NextNumber()
	local eventType = Data.pickEventType(spec, roll)
	if eventType == "RareNearbyStrike" then
		pruneTimes(rareTimes, now, 60)
		local lastRare = if #rareTimes > 0 then rareTimes[#rareTimes] else -math.huge
		local capReached = spec.rarePerMinuteCap > 0 and #rareTimes >= spec.rarePerMinuteCap
		local spacing = now - lastRare < spec.rareMinSpacing
		if capReached or spacing then
			eventType = if rng:NextNumber() < 0.6 then "DistantCloudToCloud" else "InternalCloudFlash"
		end
	end
	return eventType, now
end

local function buildPayload(eventType: string, isCluster: boolean): any
	-- Event mix comes from StormLightningData.PRESETS.storm: 54% visible
	-- cloud-to-sea bolts, 24% distant cloud-to-cloud, 22% in-cloud sheets.
	local spec = Data.getPresetSpec(currentPreset)
	local now = Workspace:GetServerTimeNow()
	local centre = computeEventCentre()
	local typeSpec = Data.TYPE_DISTANCE[eventType] or Data.TYPE_DISTANCE.InternalCloudFlash

	-- Direction: biased toward where the player is looking so bolts are seen;
	-- a minority still spawn elsewhere around the storm for scale.
	local viewDir = preferredViewDirection()
	local azimuth: number
	if viewDir ~= nil then
		local baseAz = math.atan2(viewDir.Z, viewDir.X)
		local spread = if eventType == "RareNearbyStrike" then 0.50 elseif eventType == "DistantCloudToCloud" then 0.85 else 1.15
		azimuth = baseAz + rng:NextNumber(-spread, spread)
		local behindChance = if eventType == "RareNearbyStrike" then 0.04 else 0.12
		if rng:NextNumber() < behindChance then
			azimuth = rng:NextNumber(0, math.pi * 2)
		end
	else
		azimuth = rng:NextNumber(0, math.pi * 2)
	end
	local direction = Vector3.new(math.cos(azimuth), 0, math.sin(azimuth))
	local distanceStuds = rng:NextNumber(typeSpec.min, typeSpec.max)

	-- Pull the hero bolt a little closer if the event centre is far from the origin.
	local points = buildPolyline(eventType, centre, direction, distanceStuds)
	local widthProfile = buildWidthProfile(#points)
	local branches: { { Vector3 } }? = nil
	if eventType == "RareNearbyStrike" or eventType == "DistantCloudToCloud" then
		local built = buildBranches(points, eventType, typeSpec)
		if #built > 0 then
			branches = built
		end
	end

	local intensityMin = spec.intensityMin
	local intensityMax = spec.intensityMax
	if eventType == "RareNearbyStrike" then
		intensityMin = 0.86
		intensityMax = 1.0
	end
	local intensity = rng:NextNumber(intensityMin, intensityMax)
	if isCluster then
		intensity *= 0.88
	end

	local pulseCount: number
	if eventType == "RareNearbyStrike" then
		pulseCount = if rng:NextNumber() < 0.68 then 2 else 3
	elseif eventType == "DistantCloudToCloud" then
		pulseCount = rng:NextInteger(1, 2)
	else
		local r = rng:NextNumber()
		pulseCount = if r < 0.55 then 1 elseif r < 0.86 then 2 else 3
	end

	local startLead = rng:NextNumber(Data.START_LEAD_MIN, Data.START_LEAD_MAX)
	eventCounter += 1
	local eventSeed = rng:NextInteger(1, 2147483647)

	local payload = {
		EventId = eventCounter,
		Seed = eventSeed,
		StartTime = now + startLead,
		Direction = direction,
		Type = eventType,
		Intensity = math.clamp(intensity, 0.1, 1.5),
		PulseCount = pulseCount,
		ThunderDelay = Data.serverThunderDelay(points, centre),
		DistanceStuds = distanceStuds,
		BoltPoints = points,
		WidthProfile = widthProfile,
		Branches = branches,
		Visible = eventType == "RareNearbyStrike" or eventType == "DistantCloudToCloud",
	}
	return payload
end

local function broadcastEvent(eventType: string, isCluster: boolean): ()
	local now = Workspace:GetServerTimeNow()
	local payload = buildPayload(eventType, isCluster)

	if payload.Type == "RareNearbyStrike" then
		table.insert(rareTimes, now)
	end
	table.insert(broadcastTimes, now)
	lastBroadcastAt = now

	eventRemote:FireAllClients(payload)

	-- Minimal QA/facilitation attributes (once per event, low rate).
	Workspace:SetAttribute("StormLightningEventCount", eventCounter)
	Workspace:SetAttribute("StormLightningLastType", payload.Type)
	Workspace:SetAttribute("StormLightningLastEventId", payload.EventId)
	Workspace:SetAttribute("StormLightningEffectiveMultiplier", currentFrequencyMultiplier())
end

local function scheduleClusters(baseTime: number): ()
	local spec = Data.getPresetSpec(currentPreset)
	if spec.clusterChance <= 0 then
		return
	end
	if rng:NextNumber() >= spec.clusterChance then
		return
	end
	local extra = if rng:NextNumber() < 0.30 then 2 else 1
	local due = baseTime
	for _ = 1, extra do
		if #clusterQueue >= 3 then
			break
		end
		due += rng:NextNumber(spec.clusterGapMin, spec.clusterGapMax)
		table.insert(clusterQueue, due)
	end
end

local function tryBroadcast(isCluster: boolean): ()
	local now = Workspace:GetServerTimeNow()
	if Workspace:GetAttribute("StormLightningEnabled") == false then
		if not isCluster then
			mainDue = now + 0.5
		end
		return
	end
	if #Players:GetPlayers() == 0 then
		return
	end
	if now - lastBroadcastAt < Data.MIN_BROADCAST_SPACING then
		-- keep the event for the next loop tick
		if isCluster then
			table.insert(clusterQueue, 1, now + Data.MIN_BROADCAST_SPACING)
		else
			mainDue = now + Data.MIN_BROADCAST_SPACING
		end
		return
	end
	pruneTimes(broadcastTimes, now, 60)
	if #broadcastTimes >= Data.MAX_SERVER_RATE_PER_MINUTE then
		if not isCluster then
			mainDue = now + 1.0
		end
		return
	end

	local eventType = chooseEventType(isCluster, computeEventCentre(), now)
	broadcastEvent(eventType, isCluster)
	if not isCluster then
		mainDue = now + nextGapSeconds(false)
		scheduleClusters(now)
	end
end

-- Scheduler loop --------------------------------------------------------------
local function schedulerLoop(): ()
	-- Small deterministic stagger so the first event is not always at t=0 on join.
	mainDue = Workspace:GetServerTimeNow() + rng:NextNumber(1.8, 3.2)

	while not stopped do
		local now = Workspace:GetServerTimeNow()
		local nextTime = mainDue
		local nextIsCluster = false
		if #clusterQueue > 0 and clusterQueue[1] < nextTime then
			nextTime = clusterQueue[1]
			nextIsCluster = true
		end

		-- Resume quickly when players arrive after an empty-server quiet period.
		if #Players:GetPlayers() == 0 then
			mainDue = now + 1.2
			table.clear(clusterQueue)
			task.wait(0.5)
			continue
		end

		local waitFor = nextTime - now
		if waitFor > 0.02 then
			task.wait(math.clamp(waitFor, 0.02, 0.5))
			continue
		end

		if nextIsCluster then
			table.remove(clusterQueue, 1)
			tryBroadcast(true)
		else
			tryBroadcast(false)
		end
	end
end

-- Wiring ----------------------------------------------------------------------
do
	-- Optional: existing preset request remote (client -> server).
	local presetRemote = ReplicatedStorage:FindFirstChild("StormOceanPreset")
	if presetRemote ~= nil and presetRemote:IsA("RemoteEvent") then
		bind(presetRemote.OnServerEvent, function(_player: Player, presetName: any)
			if type(presetName) == "string" and (presetName == "calm" or presetName == "normal" or presetName == "stormy") then
				setPreset(presetName, "StormOceanPreset remote")
			end
		end)
	end

	bind(viewRemote.OnServerEvent, function(player: Player, dir: any)
		if typeof(dir) == "Vector3" and dir.X == dir.X and dir.Z == dir.Z then
			local flat = Vector3.new(dir.X, 0, dir.Z)
			if flat.Magnitude > 0.05 then
				viewDirections[player] = flat.Unit
			end
		end
	end)
	bind(Players.PlayerRemoving, function(player: Player)
		viewDirections[player] = nil
	end)

	-- Optional: attributes on Workspace / ReplicatedStorage.
	local function readPresetAttribute(): ()
		local wsAttr = Workspace:GetAttribute("StormOceanPreset")
		if type(wsAttr) == "string" then
			setPreset(wsAttr, "Workspace attribute")
			return
		end
		local rsAttr = ReplicatedStorage:GetAttribute("StormOceanPreset")
		if type(rsAttr) == "string" then
			setPreset(rsAttr, "ReplicatedStorage attribute")
		end
	end
	bind(Workspace:GetAttributeChangedSignal("StormOceanPreset"), readPresetAttribute)
	bind(ReplicatedStorage:GetAttributeChangedSignal("StormOceanPreset"), readPresetAttribute)

	local initial = Workspace:GetAttribute("StormOceanPreset")
	if type(initial) ~= "string" then
		initial = ReplicatedStorage:GetAttribute("StormOceanPreset")
	end
	if type(initial) == "string" then
		currentPreset = Data.resolvePreset(initial)
	end
	Workspace:SetAttribute("StormLightningPreset", currentPreset)
	Workspace:SetAttribute("StormLightningEventCount", 0)
end

bind(script.Destroying, function()
	stopped = true
	for _, c in ipairs(connections) do
		c:Disconnect()
	end
	table.clear(connections)
	if createdRemote and eventRemote ~= nil then
		eventRemote:Destroy()
	end
	if createdViewRemote and viewRemote ~= nil then
		viewRemote:Destroy()
	end
	table.clear(viewDirections)
end)

log("ready (preset=" .. currentPreset .. ", seed=" .. tostring(sessionSeed) .. ")")
task.spawn(schedulerLoop)
