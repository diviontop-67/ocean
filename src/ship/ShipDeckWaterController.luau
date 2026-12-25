--!nonstrict
--[[
ShipDeckWaterController - server-authoritative green water (overtopping) on the
TEMPEST TIDE ship deck.

Physical model (pure helpers exported below, all volumes in stud^3):
  * Sector volumes: BowPort / BowStarboard / AftPort / AftStarboard, plus an
    optional Center sector when a ShipRoot Attachment DeckWater_Center exists
    (or opts.centerSector == true).  Each sector gets an equal deck-area share;
    capacity = clamp(area * MaxDeckDepth, SectorCapacityMin, SectorCapacityMax)
    (launch range 30..55 stud^3 per sector, <= 220 total); density is
    1 RMU/stud^3 (ShipConfig.Buoyancy).
  * Probes: ShipRoot Attachments named DeckWater_<Sector> when present, otherwise
    ShipRoot-relative defaults derived from dims:
        bow z = -Length*0.32, aft z = +Length*0.26,
        port x = -Beam*0.32, starboard x = +Beam*0.32,
        probe local Y = deckY + railHeight (default deckY=3, rail~1.4).
  * Inflow: WaterSurfaceSampler.sample(probeWorld, workspace:GetServerTimeNow(),
    scratch) per probe (raw shared clock, cached scratch per probe).  The sample
    is compared against the rail-top world Y; InwardWorld is built from the
    root CFrame each sample and the water velocity is made relative to the hull
    velocity at the probe.  greenWaterScore() is zero at/below the rail and
    monotonic in overtopping depth, inward speed, breaking and compression
    (capped 0..1).  Inflow rate is capped by MaxInflowSharePerSecond * capacity
    and by MaxEventVolume (10..25 stud^3 per sample) so one sample cannot fill
    a sector.  Invalid samples contribute zero ingress.
  * Drainage: linear scupper drainage DrainRate stud^3/s per wet sector
    (3..6), scaled by a depth factor (Depth / DrainDepthRef) and by
    StormDrainMultiplier (0.5..0.8, never zero).
  * Internal flow: water moves toward the low side using gravity rotated into
    ship-local space from the root CFrame ONLY (no linear acceleration term),
    clamped to MaxGravityScale.  Transfer mobility depends on the donor volume
    and the local gravity potential difference only (not on receiver volume),
    so a dry low-side sector fills.  Pairwise transfers conserve total volume
    and respect donor volume and receiver capacity.
  * Weight: persistent Attachment+VectorForce per sector at sector centers;
    Force = -volume * density * gravity (world down).  Attachment Y tracks the
    water centroid so heeled deck water contributes realistic roll torque.
  * Downflood: when TT_HatchesSecured is not true and any sector's local depth
    exceeds DownfloodDepth (~0.08..0.12 studs, or measured from a
    DeckWater_Hatch marker), bilge water is added through
    ShipDamageService:AddBilgeWater(amount) (server-only, clamped, no damage)
    and the same volume that was actually accepted is subtracted from the wet
    sectors, so water is never both deck weight and bilge at once.
  * Overtopping event: one-shot RemoteEvent ShipDeckOvertopped (created under
    ReplicatedStorage.TempestTide.Remotes if absent) fired with a payload
    { Sector, LocalPosition, InwardLocal, Score, Strength, InwardSpeed } using
    ship-local coordinates.  VFX reads it; no gameplay state is decided there.
  * QA attributes on ShipRoot: TT_DeckWaterVolume, TT_DeckWaterPort,
    TT_DeckWaterStarboard, TT_DeckWaterBow, TT_DeckWaterAft,
    TT_DeckWater_<Sector>, TT_DeckWaterCapacity_<Sector>,
    TT_DeckWaterArea_<Sector>, TT_DeckWaterCapacityTotal, TT_DeckWaterDepth,
    TT_DeckWaterVisibleDepthCap, TT_DeckWaterDownfloodDepth,
    TT_DeckWaterMaxScore, TT_DeckWaterOvertopped, TT_DeckWaterDownflood,
    TT_DeckWaterDownfloodTotal, TT_DeckFloodingRate,
    TT_DeckWaterHatchesSecured, TT_DeckWaterWatchdog, TT_DeckWaterSamples.

Update loop: Heartbeat accumulated to 10 Hz (bounded single step per tick with
dt clamped to MaxUpdateDt) wrapped by a pcall/elapsed-ms watchdog that zeroes
forces and stops stepping after repeated failures or over-budget steps.

API:
  new(ship, opts) -> controller
  start() / stop() / destroy()
  step(dt) / reset() / getStats() / setEnabled(enabled)
Pure exports:
  greenWaterScore, computeInflow, accumulateVolume, drainVolume,
  effectiveGravityLocal, computeWeightForce, weightForceVector,
  sectorWeightPosition, computeSectorWeight,
  applyInternalFlow, buildSectorLayout, computeDeckTotals, resolveHatchSecured,
  computeDownflood, DEFAULTS, SectorOrder, AllSectorOrder, RemoteName
]]

local ShipDeckWaterController = {}
ShipDeckWaterController.__index = ShipDeckWaterController

local SECTOR_ORDER = { "BowPort", "BowStarboard", "AftPort", "AftStarboard" }
local ALL_SECTOR_ORDER = { "BowPort", "BowStarboard", "AftPort", "AftStarboard", "Center" }
ShipDeckWaterController.SectorOrder = SECTOR_ORDER
ShipDeckWaterController.AllSectorOrder = ALL_SECTOR_ORDER
ShipDeckWaterController.RemoteName = "ShipDeckOvertopped"

local DEFAULTS = {
	Length = 56,
	Beam = 18,
	Height = 40,
	DeckY = 3.0,
	DeckFill = 0.72, -- deck footprint share of Length * Beam
	MaxDeckDepth = 0.22, -- studs; raw capacity depth = area * MaxDeckDepth
	SectorCapacityMin = 30.0, -- stud^3 launch range 30..55 per sector
	SectorCapacityMax = 55.0, -- stud^3 (4 sectors default total ~160 <= 220)
	VisibleDepthCap = 0.16, -- studs; visual sheet depth cap (launch 0.12..0.20)
	RailHeightHeightFactor = 0.065,
	RailHeightMin = 1.0,
	RailHeightMax = 2.8,
	UpdateHz = 10,
	MaxUpdateDt = 0.2,
	MaxStepMs = 6.0,
	WatchdogTripCount = 3,
	WaterDensity = 1.0,
	GravityFallback = 35.02,
	MaxGravityScale = 1.25,
	MaxInwardSpeed = 24.0, -- studs/s cap for the speed term
	OvertoppingDepthForMaxScore = 2.0, -- studs above rail for overtopping == 1
	ScoreBaseWeight = 0.50,
	ScoreSpeedWeight = 0.30,
	ScoreBreakingWeight = 0.14,
	ScoreCompressionWeight = 0.06,
	InflowDepthRate = 0.065, -- studs/s depth gain at score 1; weather-scaled and drained for survivable storms
	MaxInflowSharePerSecond = 0.28, -- max fraction of capacity per second
	MaxEventVolume = 10.0, -- stud^3 per-event/sample ingress cap (launch 10..25)
	DrainRate = 6.0, -- stud^3/s per wet sector at full depth factor (launch 3..6)
	StormDrainMultiplier = 0.80, -- 0.5..0.8, never zero
	DrainDepthRef = 0.10, -- studs depth at which scupper drainage reaches full rate
	InternalFlowRate = 0.35, -- 1/s per stud of normalized-gravity potential
	MaxInternalFlowShare = 0.25, -- max fraction exchanged per update
	DownfloodDepth = 0.08, -- studs local sector depth before open hatches leak (launch 0.08..0.12)
	DownfloodRate = 5.0, -- stud^3/s total at full excess depth
	OvertoppedScoreThreshold = 0.35,
	OvertoppedScoreRelease = 0.15,
	OvertoppedCooldown = 0.75, -- seconds between one-shot overtopped events
	OvertoppedDepth = 0.10, -- studs of water above rail required to score
}

ShipDeckWaterController.DEFAULTS = DEFAULTS

local WEATHER_INFLOW_SCALE = {
	Lull = 0.05, EyeRelief = 0.08, StormBuilding = 0.28, FullStorm = 0.72, Squall = 0.92, Extreme = 1.05,
	Calm = 0.05, Moderate = 0.20, Rough = 0.38, VeryRough = 0.65, Huge = 0.82, VeryHuge = 0.92, Phenomenal = 1.05,
	calm = 0.08, normal = 0.30, stormy = 0.70,
}

--- Weather-scaled green-water ingress: normal/Lull weather admits almost no
--- deck water, storm stages progressively increase overtopping while still
--- draining fast enough to recover. Accepts Workspace or a table with fields.
function ShipDeckWaterController.weatherInflowScale(ws)
	if ws == nil then
		return 1.0
	end
	local function attr(name)
		local ok, value = pcall(function()
			if type(ws.GetAttribute) == "function" then
				return ws:GetAttribute(name)
			end
			return ws[name]
		end)
		if ok then
			return value
		end
		return nil
	end
	local stage = attr("StormWeatherStage")
	if type(stage) == "string" and type(WEATHER_INFLOW_SCALE[stage]) == "number" then
		return math.clamp(WEATHER_INFLOW_SCALE[stage], 0.05, 1.1)
	end
	local sea = attr("StormWeatherSeaState")
	if type(sea) == "string" and type(WEATHER_INFLOW_SCALE[sea]) == "number" then
		return math.clamp(WEATHER_INFLOW_SCALE[sea], 0.05, 1.1)
	end
	local preset = attr("StormOceanPresetName")
	if type(preset) == "string" and type(WEATHER_INFLOW_SCALE[preset]) == "number" then
		return math.clamp(WEATHER_INFLOW_SCALE[preset], 0.05, 1.1)
	end
	return 1.0
end

-- Local helpers ----------------------------------------------------------------

local function clampNum(value, lo, hi)
	if value == nil or value ~= value then
		return lo
	end
	if value < lo then
		return lo
	elseif value > hi then
		return hi
	end
	return value
end

local function clamp01(value)
	if value == nil or value ~= value or value <= 0 then
		return 0
	elseif value >= 1 then
		return 1
	end
	return value
end

local function finiteNum(value, fallback)
	local n = tonumber(value)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return fallback
	end
	return n
end

local function firstFinite(...)
	local n = select("#", ...)
	for i = 1, n do
		local v = finiteNum(select(i, ...), nil)
		if v ~= nil then
			return v
		end
	end
	return nil
end

local function getAttribute(inst, name)
	if inst == nil then
		return nil
	end
	local ok, value = pcall(function()
		return inst:GetAttribute(name)
	end)
	if ok then
		return value
	end
	return nil
end

local function setAttribute(inst, name, value)
	if inst == nil then
		return false
	end
	local ok = pcall(function()
		inst:SetAttribute(name, value)
	end)
	return ok
end

local function isVector3(value)
	return value ~= nil and typeof(value) == "Vector3"
end

local function resolveService(name)
	local ok, service = pcall(function()
		return game:GetService(name)
	end)
	if ok then
		return service
	end
	return nil
end

local function resolveSiblingModule(name)
	local ok, mod = pcall(function()
		if script ~= nil and script.Parent ~= nil then
			local child = script.Parent:FindFirstChild(name)
			if child ~= nil then
				return require(child)
			end
		end
		return nil
	end)
	if ok and type(mod) == "table" then
		return mod
	end
	return nil
end

local function resolveSharedModule(name)
	local ok, mod = pcall(function()
		local rs = game:GetService("ReplicatedStorage")
		for _, folderName in ipairs({ "OceanShared", "ShipShared" }) do
			local folder = rs:FindFirstChild(folderName)
			if folder ~= nil then
				local child = folder:FindFirstChild(name)
				if child ~= nil then
					return require(child)
				end
			end
		end
		return nil
	end)
	if ok and type(mod) == "table" then
		return mod
	end
	return resolveSiblingModule(name)
end

-- Pure formulas (exported for tests) -------------------------------------------

--- Green-water overtopping score in [0, 1].
--- Zero whenever the water surface is at or below the rail top.  Monotonic
--- (non-decreasing) in overtopping depth, inward speed, breaking, compression.
function ShipDeckWaterController.greenWaterScore(waterHeight, railTopY, inwardSpeed, breaking, compression)
	local height = finiteNum(waterHeight, nil)
	local rail = finiteNum(railTopY, nil)
	if height == nil or rail == nil then
		return 0
	end
	local depth = height - rail
	if depth <= 0 then
		return 0
	end
	local overtopping = clamp01(depth / DEFAULTS.OvertoppingDepthForMaxScore)
	local speed = clamp01(finiteNum(inwardSpeed, 0) / DEFAULTS.MaxInwardSpeed)
	local brk = clamp01(finiteNum(breaking, 0))
	local comp = clamp01(finiteNum(compression, 0))
	local score = overtopping
		* (
			DEFAULTS.ScoreBaseWeight
			+ DEFAULTS.ScoreSpeedWeight * speed
			+ DEFAULTS.ScoreBreakingWeight * brk
			+ DEFAULTS.ScoreCompressionWeight * comp
		)
	return clamp01(score)
end

--- Inflow volume (stud^3) added to one sector over dt for a score/speed pair.
--- Rate is capped by MaxInflowSharePerSecond * capacity and the result by
--- MaxEventVolume, so a single noisy sample cannot fill a sector.
function ShipDeckWaterController.computeInflow(area, score, inwardSpeed, dt, opts)
	opts = opts or {}
	local safeArea = math.max(0, finiteNum(area, 0))
	local safeDt = math.max(0, finiteNum(dt, 0))
	if safeArea <= 0 or safeDt <= 0 then
		return 0
	end
	local s = clamp01(finiteNum(score, 0))
	if s <= 0 then
		return 0
	end
	local maxSpeed = finiteNum(opts.MaxInwardSpeed, DEFAULTS.MaxInwardSpeed)
	local speedFrac = clamp01(finiteNum(inwardSpeed, 0) / math.max(maxSpeed, 1e-4))
	local depthRate = finiteNum(opts.InflowDepthRate, DEFAULTS.InflowDepthRate) * s * (0.6 + 0.4 * speedFrac)
	local maxDepth = finiteNum(opts.MaxDeckDepth, DEFAULTS.MaxDeckDepth)
	local maxDepthRate = finiteNum(opts.MaxInflowSharePerSecond, DEFAULTS.MaxInflowSharePerSecond) * maxDepth
	if depthRate > maxDepthRate then
		depthRate = maxDepthRate
	end
	local volume = clampNum(safeArea * depthRate * safeDt, 0, safeArea * maxDepth)
	local maxEvent = math.max(0, finiteNum(opts.MaxEventVolume, DEFAULTS.MaxEventVolume))
	if maxEvent > 0 and volume > maxEvent then
		volume = maxEvent
	end
	return volume
end

--- Add an already-integrated inflow volume (stud^3) to a sector volume,
--- clamped to [0, capacity].
function ShipDeckWaterController.accumulateVolume(volume, capacity, inflowVolume)
	local cap = math.max(0, finiteNum(capacity, 0))
	local vol = clampNum(finiteNum(volume, 0), 0, cap)
	local add = finiteNum(inflowVolume, 0)
	if add ~= add or add <= 0 then
		return vol
	end
	return clampNum(vol + add, 0, cap)
end

--- Non-negative scupper drainage in stud^3/s.  `rate` is DrainRate (3..6
--- stud^3/s per wet sector); opts.Depth / opts.DrainDepthRef apply the shallow
--- depth factor and opts.StormDrainMultiplier (0.5..0.8) reduces drainage in a
--- storm without ever zeroing it.  Result is always in [0, volume].
function ShipDeckWaterController.drainVolume(volume, dt, rate, opts)
	local vol = math.max(0, finiteNum(volume, 0))
	if vol <= 0 then
		return 0
	end
	local safeDt = math.max(0, finiteNum(dt, 0))
	local r = math.max(0, finiteNum(rate, DEFAULTS.DrainRate))
	if safeDt <= 0 or r <= 0 then
		return vol
	end
	local mult = 1
	if opts ~= nil then
		mult = clampNum(finiteNum(opts.StormDrainMultiplier, 1), 0, 1)
		local depthRef = math.max(0.01, finiteNum(opts.DrainDepthRef, DEFAULTS.DrainDepthRef))
		local depth = math.max(0, finiteNum(opts.Depth, depthRef))
		mult *= clamp01(depth / depthRef)
	end
	local out = vol - r * mult * safeDt
	if out <= 1e-4 then
		return 0
	end
	return out
end

--- World gravity rotated into ship-local space from the root CFrame ONLY
--- (no linear acceleration term), clamped to maxGravity magnitude.
function ShipDeckWaterController.effectiveGravityLocal(cf, gravity, maxGravity)
	local g = finiteNum(gravity, DEFAULTS.GravityFallback)
	if g < 0 then
		g = -g
	end
	local gWorld = Vector3.new(0, -g, 0)
	local cap = finiteNum(maxGravity, g * DEFAULTS.MaxGravityScale)
	if cap < 0 then
		cap = 0
	end
	local gLocal = gWorld
	if cf ~= nil and cf.VectorToObjectSpace ~= nil then
		local ok, transformed = pcall(function()
			return cf:VectorToObjectSpace(gWorld)
		end)
		if ok and isVector3(transformed) then
			gLocal = transformed
		end
	end
	local mag = gLocal.Magnitude
	if mag ~= mag or mag <= 1e-9 then
		return Vector3.new(0, -g, 0)
	end
	if mag > cap and cap > 0 then
		gLocal = gLocal * (cap / mag)
	end
	if not isVector3(gLocal) or gLocal.X ~= gLocal.X or gLocal.Y ~= gLocal.Y or gLocal.Z ~= gLocal.Z then
		return Vector3.new(0, -g, 0)
	end
	return gLocal
end

--- Scalar weight force magnitude (RMU*stud/s^2) = volume * density * gravity.
function ShipDeckWaterController.computeWeightForce(volume, density, gravity)
	local vol = math.max(0, finiteNum(volume, 0))
	local rho = math.max(0, finiteNum(density, DEFAULTS.WaterDensity))
	local g = math.max(0, finiteNum(gravity, DEFAULTS.GravityFallback))
	local force = vol * rho * g
	if force ~= force or force == math.huge then
		return 0
	end
	return force
end

--- World-space weight force vector for a sector: (0, -volume*density*g, 0).
function ShipDeckWaterController.weightForceVector(volume, density, gravity)
	return Vector3.new(0, -ShipDeckWaterController.computeWeightForce(volume, density, gravity), 0)
end

--- ShipRoot-local application point for a sector's water weight.  The offset
--- is local to the hull (XZ sector centre + deckY + half local water depth), so
--- the Attachment rotates with the ship: heeled deck water on the low side is
--- weighted down there, producing a natural roll/small sway moment purely from
--- the existing world-down VectorForce (no torque impulse, no CFrame change).
function ShipDeckWaterController.sectorWeightPosition(sector, depth, maxDeckDepth)
	local sx = finiteNum(sector and sector.x, 0)
	local sz = finiteNum(sector and sector.z, 0)
	local deckY = finiteNum(sector and sector.deckY, DEFAULTS.DeckY)
	local cap = math.max(0.01, finiteNum(maxDeckDepth, DEFAULTS.MaxDeckDepth))
	local d = clampNum(finiteNum(depth, 0), 0, cap)
	return Vector3.new(sx, deckY + d * 0.5, sz)
end

--- Pure description of one sector's deck-water weight application:
--- { Volume, Magnitude, Force (world-down), LocalPosition }.  Volume/force
--- grow smoothly with accumulated water (inflow is capped per sample and per
--- second), so weight is added gradually through the persistent
--- Attachment+VectorForce path rather than as an impulse or mass/CoM edit.
function ShipDeckWaterController.computeSectorWeight(volume, density, gravity, sector, maxDeckDepth)
	local vol = math.max(0, finiteNum(volume, 0))
	local magnitude = ShipDeckWaterController.computeWeightForce(vol, density, gravity)
	local cap = math.max(0.01, finiteNum(maxDeckDepth, DEFAULTS.MaxDeckDepth))
	local area = if sector ~= nil then finiteNum(sector.area, 0) else 0
	local depth = if area > 0 then clampNum(vol / area, 0, cap) else 0
	return {
		Volume = vol,
		Magnitude = magnitude,
		Force = Vector3.new(0, -magnitude, 0),
		LocalPosition = ShipDeckWaterController.sectorWeightPosition(sector, depth, cap),
	}
end

--- Pure sector layout from ship dims and optional DeckWater_* attachment
--- overrides.  Each sector returns local probe/center coordinates, area
--- (stud^2), capacity (stud^3), rail Y and unit inward direction.
function ShipDeckWaterController.buildSectorLayout(dims, overrides, opts)
	opts = opts or {}
	local d = dims or {}
	local length = math.max(4, finiteNum(d.Length, DEFAULTS.Length))
	local beam = math.max(2, finiteNum(d.Beam, DEFAULTS.Beam))
	local height = math.max(2, finiteNum(d.Height, DEFAULTS.Height))
	local deckY = finiteNum(d.DeckY, DEFAULTS.DeckY)
	local railHeight = firstFinite(
		opts.railHeight,
		d.RailHeight,
		math.clamp(height * DEFAULTS.RailHeightHeightFactor, DEFAULTS.RailHeightMin, DEFAULTS.RailHeightMax)
	)
	local deckFill = clampNum(finiteNum(opts.deckFill, DEFAULTS.DeckFill), 0.2, 1.0)
	local maxDepth = math.max(0.1, finiteNum(opts.maxDeckDepth, DEFAULTS.MaxDeckDepth))
	local halfL = length * 0.5
	local halfB = beam * 0.5
	-- Keep the bow/aft and port/starboard offsets inside the hull footprint.
	local portX = -math.min(beam * 0.32, halfB * 0.9)
	local starboardX = math.min(beam * 0.32, halfB * 0.9)
	local bowZ = -math.min(length * 0.32, halfL * 0.9)
	local aftZ = math.min(length * 0.26, halfL * 0.9)

	local hasCenter = (overrides ~= nil and overrides.Center ~= nil) or opts.centerSector == true
	local names = {}
	for _, name in ipairs(SECTOR_ORDER) do
		names[#names + 1] = name
	end
	if hasCenter then
		names[#names + 1] = "Center"
	end
	local share = 1 / #names
	local deckArea = length * beam * deckFill
	local sectorArea = deckArea * share
	local capMin = math.max(0, finiteNum(opts.sectorCapacityMin, DEFAULTS.SectorCapacityMin))
	local capMax = math.max(capMin, finiteNum(opts.sectorCapacityMax, DEFAULTS.SectorCapacityMax))

	local specs = {
		BowPort = { x = portX, z = bowZ, inward = Vector3.new(1, 0, 1), isBow = true, isPort = true },
		BowStarboard = { x = starboardX, z = bowZ, inward = Vector3.new(-1, 0, 1), isBow = true, isPort = false },
		AftPort = { x = portX, z = aftZ, inward = Vector3.new(1, 0, -1), isBow = false, isPort = true },
		AftStarboard = { x = starboardX, z = aftZ, inward = Vector3.new(-1, 0, -1), isBow = false, isPort = false },
		Center = { x = 0, z = 0, inward = Vector3.new(0, 0, 0), isBow = false, isPort = false },
	}

	local layout = {}
	for i, name in ipairs(names) do
		local spec = specs[name]
		local override = if overrides ~= nil then overrides[name] else nil
		local x, z = spec.x, spec.z
		local railTopY = deckY + railHeight
		local probeLocal = Vector3.new(x, railTopY, z)
		if override ~= nil then
			local pos = override.position
			if isVector3(pos) then
				x = pos.X
				z = pos.Z
			end
			if finiteNum(override.railTopY, nil) ~= nil then
				railTopY = override.railTopY
			elseif isVector3(pos) and pos.Y > deckY + 0.05 then
				railTopY = pos.Y
			end
			probeLocal = Vector3.new(x, railTopY, z)
		end
		local inward = spec.inward
		if inward.Magnitude > 1e-6 then
			inward = inward.Unit
		end
		local area = math.max(0.01, finiteNum(override ~= nil and override.area or nil, sectorArea))
		local capacity = clampNum(area * maxDepth, capMin, capMax)
		local overrideCap = override ~= nil and finiteNum(override.capacity, nil) or nil
		if overrideCap ~= nil and overrideCap > 0 then
			capacity = math.max(area * 0.05, overrideCap)
		end
		layout[i] = {
			name = name,
			index = i,
			x = x,
			z = z,
			share = share,
			area = area,
			capacity = capacity,
			deckY = deckY,
			railHeight = railHeight,
			railLocalY = railTopY,
			probeLocal = probeLocal,
			localPosition = probeLocal,
			centerLocal = Vector3.new(x, deckY, z),
			inwardLocal = inward,
			inwardX = inward.X,
			inwardZ = inward.Z,
			isBow = spec.isBow,
			isPort = spec.isPort,
			isCenter = name == "Center",
			deckFill = deckFill,
			maxDeckDepth = maxDepth,
			length = length,
			beam = beam,
		}
	end
	return layout
end

--- Sum sector volumes into total/directional sums (stud^3) and average depth.
--- Center volume contributes half to each side/end so the sums remain useful
--- for VFX and QA when the optional Center sector is active.
function ShipDeckWaterController.computeDeckTotals(sectors, volumes)
	local total, port, starboard, bow, aft, totalArea = 0, 0, 0, 0, 0, 0
	if sectors ~= nil then
		for i, sector in ipairs(sectors) do
			local v = math.max(0, finiteNum(volumes ~= nil and volumes[i] or sector.volume, 0))
			total += v
			totalArea += math.max(0, finiteNum(sector.area, 0))
			local name = sector.name
			if name == "BowPort" then
				bow += v
				port += v
			elseif name == "BowStarboard" then
				bow += v
				starboard += v
			elseif name == "AftPort" then
				aft += v
				port += v
			elseif name == "AftStarboard" then
				aft += v
				starboard += v
			else
				bow += v * 0.5
				aft += v * 0.5
				port += v * 0.5
				starboard += v * 0.5
			end
		end
	end
	local depth = if totalArea > 0 then total / totalArea else 0
	return {
		Total = total,
		Port = port,
		Starboard = starboard,
		Bow = bow,
		Aft = aft,
		TotalArea = totalArea,
		Depth = depth,
	}
end

--- Hatch secured flag from a TT_HatchesSecured attribute value.
function ShipDeckWaterController.resolveHatchSecured(value)
	if value == true or value == 1 then
		return true
	end
	if type(value) == "string" then
		local s = string.lower(value)
		return s == "true" or s == "secured" or s == "closed" or s == "1"
	end
	return false
end

--- Bilge volume (stud^3; bilge units) that downfloods from one sector over dt.
--- Zero when hatches are secured or the sector's local depth
--- (volume / area) is at/below DownfloodDepth (~0.08..0.12 studs).
function ShipDeckWaterController.computeDownflood(totalVolume, totalArea, hatchesSecured, dt, opts)
	if hatchesSecured == true then
		return 0
	end
	opts = opts or {}
	local safeDt = math.max(0, finiteNum(dt, 0))
	local area = math.max(0, finiteNum(totalArea, 0))
	local volume = math.max(0, finiteNum(totalVolume, 0))
	if safeDt <= 0 or area <= 0 or volume <= 0 then
		return 0
	end
	local threshold = math.max(0.01, finiteNum(opts.DownfloodDepth, DEFAULTS.DownfloodDepth))
	local depth = volume / area
	if depth <= threshold then
		return 0
	end
	local ramp = clamp01((depth - threshold) / threshold)
	local rate = math.max(0, finiteNum(opts.DownfloodRate, DEFAULTS.DownfloodRate))
	return clampNum(rate * ramp * safeDt, 0, rate * safeDt)
end

--- Exchange water between sectors toward the low side (direction of gravity
--- projected into ship-local XZ).  Total volume is conserved; receiver capacity
--- and donor volume are respected.  Returns (outVolumes, movedVolume).
function ShipDeckWaterController.applyInternalFlow(volumes, sectors, gravityLocal, dt, opts, out)
	opts = opts or {}
	local n = if sectors ~= nil then #sectors else 0
	out = out or {}
	for i = 1, n do
		local cap = math.max(0, finiteNum(sectors[i].capacity, 0))
		out[i] = clampNum(finiteNum(volumes ~= nil and volumes[i] or nil, 0), 0, cap)
	end
	if n < 2 then
		return out, 0
	end
	local safeDt = math.max(0, finiteNum(dt, 0))
	local gx, gz = 0, 0
	if isVector3(gravityLocal) then
		local mag = gravityLocal.Magnitude
		if mag == mag and mag > 1e-6 then
			gx = gravityLocal.X / mag
			gz = gravityLocal.Z / mag
		end
	end
	if safeDt <= 0 or (math.abs(gx) < 1e-6 and math.abs(gz) < 1e-6) then
		return out, 0
	end
	local rate = math.max(0, finiteNum(opts.InternalFlowRate, DEFAULTS.InternalFlowRate))
	local maxShare = clamp01(finiteNum(opts.MaxInternalFlowShare, DEFAULTS.MaxInternalFlowShare))
	if rate <= 0 or maxShare <= 0 then
		return out, 0
	end
	local moved = 0
	for i = 1, n - 1 do
		local si = sectors[i]
		local pi = gx * si.x + gz * si.z
		for j = i + 1, n do
			local sj = sectors[j]
			local pj = gx * sj.x + gz * sj.z
			local diff = pj - pi
			if math.abs(diff) > 1e-5 then
				local sender, receiver, senderIdx, receiverIdx
				-- Higher potential (pj > pi) is the downhill/low side.
				if diff > 0 then
					sender, receiver, senderIdx, receiverIdx = i, j, i, j
				else
					sender, receiver, senderIdx, receiverIdx = j, i, j, i
				end
				local vs = out[senderIdx]
				local vr = out[receiverIdx]
				if vs > 0 then
					local capR = math.max(0, finiteNum(sectors[receiver].capacity, 0))
					local room = math.max(0, capR - vr)
					if room > 0 then
						-- Mobility depends on donor volume and local potential
						-- difference only, NEVER on receiver volume: a dry
						-- low-side sector must still fill from the high side.
						local mobility = clampNum(rate * math.abs(diff) * safeDt, 0, maxShare)
						local flow = math.min(vs * mobility, vs, room)
						if flow > 0 then
							out[senderIdx] = vs - flow
							out[receiverIdx] = vr + flow
							moved += flow
						end
					end
				end
			end
		end
	end
	return out, moved
end

-- Controller internals ---------------------------------------------------------

local function resolveDims(ship, root, config, opts)
	local base = if ship ~= nil then ship.dims else nil
	local shipCfg = if config ~= nil and config.Ship ~= nil then config.Ship else {}
	local length = firstFinite(
		base ~= nil and base.Length or nil,
		getAttribute(root, "ShipLength"),
		shipCfg.Length,
		DEFAULTS.Length
	)
	local beam = firstFinite(
		base ~= nil and base.Beam or nil,
		getAttribute(root, "ShipBeam"),
		shipCfg.Beam,
		DEFAULTS.Beam
	)
	local height = firstFinite(
		base ~= nil and base.Height or nil,
		getAttribute(root, "ShipHeight"),
		shipCfg.Height,
		DEFAULTS.Height
	)
	local deckY = firstFinite(
		base ~= nil and base.DeckY or nil,
		getAttribute(root, "ShipDeckY"),
		opts.deckY,
		shipCfg.DeckY,
		DEFAULTS.DeckY
	)
	local railHeight = firstFinite(
		opts.railHeight,
		base ~= nil and base.RailHeight or nil,
		getAttribute(root, "ShipRailHeight"),
		math.clamp(height * DEFAULTS.RailHeightHeightFactor, DEFAULTS.RailHeightMin, DEFAULTS.RailHeightMax)
	)
	return {
		Length = length,
		Beam = beam,
		Height = height,
		DeckY = deckY,
		RailHeight = railHeight,
	}
end

local function collectAttachmentOverrides(root)
	if root == nil then
		return nil
	end
	local overrides = nil
	for _, name in ipairs(ALL_SECTOR_ORDER) do
		local ok, att = pcall(function()
			return root:FindFirstChild("DeckWater_" .. name)
		end)
		if ok and att ~= nil then
			overrides = overrides or {}
			local entry = {}
			local okPos, pos = pcall(function()
				return att.Position
			end)
			if okPos and isVector3(pos) then
				entry.position = pos
			end
			local rail = getAttribute(att, "RailTopY")
			if finiteNum(rail, nil) ~= nil then
				entry.railTopY = rail
			end
			local area = getAttribute(att, "Area")
			if finiteNum(area, nil) ~= nil and area > 0 then
				entry.area = area
			end
			local cap = getAttribute(att, "Capacity")
			if finiteNum(cap, nil) ~= nil and cap > 0 then
				entry.capacity = cap
			end
			overrides[name] = entry
		end
	end
	return overrides
end

local function resolveDownfloodDepth(root, opts)
	local explicit = finiteNum(opts.DownfloodDepth, nil)
	if explicit ~= nil then
		return math.max(0.01, explicit)
	end
	if root ~= nil then
		local rootAttr = finiteNum(getAttribute(root, "TT_DeckWaterDownfloodDepth"), nil)
		if rootAttr ~= nil and rootAttr > 0 then
			return rootAttr
		end
		local ok, hatch = pcall(function()
			return root:FindFirstChild("DeckWater_Hatch")
		end)
		if ok and hatch ~= nil then
			for _, attrName in ipairs({ "DownfloodDepth", "DepthThreshold", "Threshold" }) do
				local v = finiteNum(getAttribute(hatch, attrName), nil)
				if v ~= nil and v > 0 then
					return v
				end
			end
			local okPos, pos = pcall(function()
				return hatch.Position
			end)
			if okPos and isVector3(pos) then
				local deckY = finiteNum(getAttribute(root, "ShipDeckY"), DEFAULTS.DeckY)
				local measured = pos.Y - deckY
				if measured > 0.01 then
					return measured
				end
			end
		end
	end
	return DEFAULTS.DownfloodDepth
end

local function resolveRoot(ship, ws, opts)
	if opts.root ~= nil then
		return opts.root
	end
	if ship ~= nil then
		if ship.root ~= nil then
			return ship.root
		end
		local model = ship.model
		if model ~= nil then
			local root = model.PrimaryPart
			if root == nil then
				local ok, child = pcall(function()
					return model:FindFirstChild("ShipRoot")
				end)
				if ok then
					root = child
				end
			end
			if root ~= nil then
				return root
			end
		end
	end
	if ws ~= nil then
		local ok, model = pcall(function()
			return ws:FindFirstChild("ExistingShip")
		end)
		if ok and model ~= nil then
			local root = nil
			pcall(function()
				root = model.PrimaryPart or model:FindFirstChild("ShipRoot")
			end)
			if root ~= nil then
				return root
			end
		end
	end
	return nil
end

local function resolveUnitsSampler(opts)
	local sampler = opts.sampler
	if sampler == nil then
		sampler = resolveSharedModule("WaterSurfaceSampler")
	end
	local units = opts.units
	if units == nil then
		units = resolveSharedModule("PhysicsUnits")
	end
	return sampler, units
end

function ShipDeckWaterController.new(ship, opts)
	opts = opts or {}
	local self = setmetatable({}, ShipDeckWaterController)
	self.ship = ship
	self.opts = opts
	self.ws = opts.workspace or resolveService("Workspace")
	self.config = opts.config or resolveSiblingModule("ShipConfig")
	self.sampler, self.units = resolveUnitsSampler(opts)
	self.root = resolveRoot(ship, self.ws, opts)
	self.shipDamage = opts.shipDamage
	self.getShipDamage = if type(opts.getShipDamage) == "function" then opts.getShipDamage else nil
	self.density = math.max(0.01, finiteNum(opts.waterDensity, DEFAULTS.WaterDensity))
	self.gravityOverride = finiteNum(opts.gravity, nil)
	self.maxGravityScale = math.max(0.1, finiteNum(opts.maxGravityScale, DEFAULTS.MaxGravityScale))
	self.updateHz = math.clamp(finiteNum(opts.updateHz, DEFAULTS.UpdateHz), 1, 10)
	self.maxUpdateDt = math.max(0.05, finiteNum(opts.maxUpdateDt, DEFAULTS.MaxUpdateDt))
	self.maxStepMs = math.max(0.5, finiteNum(opts.maxStepMs, DEFAULTS.MaxStepMs))
	self.watchdogTripCount = math.max(1, finiteNum(opts.watchdogTripCount, DEFAULTS.WatchdogTripCount))
	self.maxInwardSpeed = math.max(1, finiteNum(opts.maxInwardSpeed, DEFAULTS.MaxInwardSpeed))
	self.maxDeckDepth = math.max(0.1, finiteNum(opts.maxDeckDepth, DEFAULTS.MaxDeckDepth))
	self.drainRate = math.max(0, finiteNum(opts.drainRate, DEFAULTS.DrainRate))
	self.stormDrainMultiplier = clampNum(
		finiteNum(opts.stormDrainMultiplier, DEFAULTS.StormDrainMultiplier),
		0.0,
		1.0
	)
	self.drainDepthRef = math.max(0.01, finiteNum(opts.DrainDepthRef, DEFAULTS.DrainDepthRef))
	self.visibleDepthCap = clampNum(
		finiteNum(opts.visibleDepthCap, DEFAULTS.VisibleDepthCap),
		0.12,
		0.20
	)
	self.overtoppedThreshold = finiteNum(opts.overtoppedThreshold, DEFAULTS.OvertoppedScoreThreshold)
	self.overtoppedRelease = finiteNum(opts.overtoppedRelease, DEFAULTS.OvertoppedScoreRelease)
	self.overtoppedCooldown = math.max(0, finiteNum(opts.overtoppedCooldown, DEFAULTS.OvertoppedCooldown))
	self.remote = opts.remote
	local downfloodDepth = resolveDownfloodDepth(self.root, opts)
	self.tuning = {
		MaxInwardSpeed = self.maxInwardSpeed,
		InflowDepthRate = finiteNum(opts.InflowDepthRate, DEFAULTS.InflowDepthRate),
		MaxInflowSharePerSecond = finiteNum(opts.MaxInflowSharePerSecond, DEFAULTS.MaxInflowSharePerSecond),
		MaxDeckDepth = self.maxDeckDepth,
		MaxEventVolume = finiteNum(opts.MaxEventVolume, DEFAULTS.MaxEventVolume),
		DownfloodDepth = downfloodDepth,
		DownfloodRate = finiteNum(opts.DownfloodRate, DEFAULTS.DownfloodRate),
	}
	self.flowOpts = {
		InternalFlowRate = finiteNum(opts.InternalFlowRate, DEFAULTS.InternalFlowRate),
		MaxInternalFlowShare = finiteNum(opts.MaxInternalFlowShare, DEFAULTS.MaxInternalFlowShare),
	}

	local dims = resolveDims(ship, self.root, self.config, opts)
	self.dims = dims
	local overrides = collectAttachmentOverrides(self.root)
	self.sectors = ShipDeckWaterController.buildSectorLayout(dims, overrides, {
		railHeight = dims.RailHeight,
		centerSector = opts.centerSector == true,
		deckFill = opts.deckFill,
		maxDeckDepth = self.maxDeckDepth,
		sectorCapacityMin = opts.sectorCapacityMin,
		sectorCapacityMax = opts.sectorCapacityMax,
	})
	self.volumes = {}
	self._scores = {}
	self._samples = {}
	self._overtoppedActive = {}
	self._overtoppedUntil = {}
	self._flowScratch = {}
	self._downfloodScratch = {}
	self._drainOpts = {
		Depth = 0,
		DrainDepthRef = self.drainDepthRef,
		StormDrainMultiplier = self.stormDrainMultiplier,
	}
	for i, sector in ipairs(self.sectors) do
		self.volumes[i] = 0
		self._scores[i] = 0
		self._downfloodScratch[i] = 0
		self._samples[i] = {
			Height = 0,
			Normal = Vector3.new(0, 1, 0),
			Velocity = Vector3.zero,
			Breaking = 0,
			BreakingPotential = 0,
			FoamMask = 0,
			Compression = 0,
			Valid = true,
		}
		self._overtoppedActive[i] = false
		self._overtoppedUntil[i] = -math.huge
		sector.volume = 0
		sector.forceValue = Vector3.zero
		sector.attachment = nil
		sector.vectorForce = nil
	end

	local hasInstance = false
	if opts.createInstances ~= false then
		pcall(function()
			hasInstance = Instance ~= nil
		end)
	end
	self.useInstances = hasInstance
	if hasInstance and self.root ~= nil then
		self:_createForceObjects()
	end

	self._conn = nil
	self._destroyed = false
	self._enabled = true
	self._watchdogTripped = false
	self._watchdogFails = 0
	self._accum = 0
	self._lastStepClock = nil
	self.lastStepMs = 0
	self.lastError = nil
	self.lastDownflood = 0
	self.downfloodTotal = 0
	self._poolDebug = nil
	self.stats = {
		sectorVolumes = self.volumes,
		totalVolume = 0,
		portVolume = 0,
		starboardVolume = 0,
		bowVolume = 0,
		aftVolume = 0,
		depth = 0,
		maxScore = 0,
		sectorScores = self._scores,
		overtopped = false,
		hatchesSecured = false,
		downflood = 0,
		downfloodTotal = 0,
		samples = 0,
		updates = 0,
		lastStepMs = 0,
		updateHz = self.updateHz,
		watchdogTripped = false,
		failures = 0,
	}
	self:reset()
	return self
end

function ShipDeckWaterController:_createForceObjects()
	local root = self.root
	if root == nil then
		return
	end
	for _, sector in ipairs(self.sectors) do
		local attName = "DeckWaterSector_" .. sector.name
		local forceName = "DeckWaterForce_" .. sector.name
		local att, vf = nil, nil
		pcall(function()
			local existingAtt = root:FindFirstChild(attName)
			if existingAtt ~= nil and existingAtt:IsA("Attachment") then
				att = existingAtt
			else
				att = Instance.new("Attachment")
				att.Name = attName
				att.Parent = root
			end
			att.Position = sector.centerLocal
			local existingForce = root:FindFirstChild(forceName)
			if existingForce ~= nil and existingForce:IsA("VectorForce") then
				vf = existingForce
			else
				vf = Instance.new("VectorForce")
				vf.Name = forceName
				vf.Parent = root
			end
			vf.Attachment0 = att
			vf.ApplyAtCenterOfMass = false
			vf.RelativeTo = Enum.ActuatorRelativeTo.World
			vf.Force = Vector3.zero
		end)
		sector.attachment = att
		sector.vectorForce = vf
	end
end

function ShipDeckWaterController:_getPoolDebug()
	if self._poolDebug ~= nil and self._poolDebug.Parent ~= nil then
		return self._poolDebug
	end
	local ws = self.ws
	if ws == nil then
		return nil
	end
	local ok, folder = pcall(function()
		return ws:FindFirstChild("PoolDebug")
	end)
	if ok and folder ~= nil then
		self._poolDebug = folder
		return folder
	end
	if self.useInstances then
		local created = false
		pcall(function()
			folder = Instance.new("Folder")
			folder.Name = "PoolDebug"
			folder.Parent = ws
			created = true
		end)
		if created then
			self._poolDebug = folder
			return folder
		end
	end
	return nil
end

function ShipDeckWaterController:_resolveGravity()
	if self.gravityOverride ~= nil and self.gravityOverride > 0 then
		return self.gravityOverride
	end
	local ws = self.ws
	if ws ~= nil then
		local ok, g = pcall(function()
			return ws.Gravity
		end)
		local gn = finiteNum(g, nil)
		if ok and gn ~= nil and gn > 0 then
			return gn
		end
	end
	if self.units ~= nil then
		local ug = finiteNum(self.units.GravityStudsPerSecond2, nil)
		if ug ~= nil and ug > 0 then
			return ug
		end
	end
	return DEFAULTS.GravityFallback
end

function ShipDeckWaterController:_isHatchesSecured()
	local value = getAttribute(self.root, "TT_HatchesSecured")
	if value == nil and self.ship ~= nil and self.ship.model ~= nil then
		value = getAttribute(self.ship.model, "TT_HatchesSecured")
	end
	if value == nil and self.ws ~= nil then
		value = getAttribute(self.ws, "TT_HatchesSecured")
	end
	return ShipDeckWaterController.resolveHatchSecured(value)
end

function ShipDeckWaterController:_ensureRemote()
	if self.remote ~= nil then
		return self.remote
	end
	local remote = nil
	pcall(function()
		local rs = game:GetService("ReplicatedStorage")
		local tide = rs:FindFirstChild("TempestTide")
		if tide == nil then
			tide = Instance.new("Folder")
			tide.Name = "TempestTide"
			tide.Parent = rs
		end
		local remotes = tide:FindFirstChild("Remotes")
		if remotes == nil then
			remotes = Instance.new("Folder")
			remotes.Name = "Remotes"
			remotes.Parent = tide
		end
		local existing = remotes:FindFirstChild(ShipDeckWaterController.RemoteName)
		if existing ~= nil and existing:IsA("RemoteEvent") then
			remote = existing
		else
			if existing ~= nil then
				existing:Destroy()
			end
			local created = Instance.new("RemoteEvent")
			created.Name = ShipDeckWaterController.RemoteName
			created.Parent = remotes
			remote = created
		end
	end)
	if remote ~= nil then
		self.remote = remote
	end
	return remote
end

function ShipDeckWaterController:_fireOvertopped(sector, score, inwardSpeed)
	local remote = self.remote
	if remote == nil then
		remote = self:_ensureRemote()
	end
	if remote == nil then
		return false
	end
	local payload = {
		Sector = sector.name,
		LocalPosition = Vector3.new(sector.x, sector.deckY, sector.z),
		InwardLocal = sector.inwardLocal,
		Score = score,
		Strength = clamp01(score),
		InwardSpeed = inwardSpeed,
	}
	local ok = pcall(function()
		remote:FireAllClients(payload)
	end)
	return ok
end

function ShipDeckWaterController:_applySectorForce(index, sector, depth, force)
	sector.volume = self.volumes[index]
	sector.forceValue = force
	if sector.vectorForce ~= nil then
		pcall(function()
			sector.vectorForce.Force = force
		end)
	end
	if sector.attachment ~= nil then
		local pos = ShipDeckWaterController.sectorWeightPosition(sector, depth, self.maxDeckDepth)
		pcall(function()
			sector.attachment.Position = pos
		end)
	end
end

function ShipDeckWaterController:_zeroForces()
	for i, sector in ipairs(self.sectors) do
		self:_applySectorForce(i, sector, 0, Vector3.zero)
	end
end

function ShipDeckWaterController:_tripWatchdog(reason)
	if self._watchdogTripped then
		return
	end
	self._watchdogTripped = true
	self._watchdogReason = reason
	self.stats.watchdogTripped = true
	self:_zeroForces()
	setAttribute(self.root, "TT_DeckWaterWatchdog", true)
	local dbg = self:_getPoolDebug()
	if dbg ~= nil then
		setAttribute(dbg, "TT_DeckWaterWatchdog", true)
		setAttribute(dbg, "TT_DeckWaterWatchdogReason", tostring(reason))
	end
end

function ShipDeckWaterController:setEnabled(enabled)
	self._enabled = enabled == true
	if not self._enabled then
		self:_zeroForces()
	end
end

function ShipDeckWaterController:getStats()
	return self.stats
end

function ShipDeckWaterController:_publishQA(totals, maxScore, overtoppedAny, hatchesSecured, bilge, floodingRate)
	local root = self.root
	local totalCapacity = 0
	for _, sector in ipairs(self.sectors) do
		totalCapacity += sector.capacity
	end
	local samples = self.stats.samples
	setAttribute(root, "TT_DeckWaterVolume", totals.Total)
	setAttribute(root, "TT_DeckWaterPort", totals.Port)
	setAttribute(root, "TT_DeckWaterStarboard", totals.Starboard)
	setAttribute(root, "TT_DeckWaterBow", totals.Bow)
	setAttribute(root, "TT_DeckWaterAft", totals.Aft)
	setAttribute(root, "TT_DeckWaterCapacityTotal", totalCapacity)
	setAttribute(root, "TT_DeckWaterDepth", totals.Depth)
	setAttribute(root, "TT_DeckWaterVisibleDepthCap", self.visibleDepthCap)
	setAttribute(root, "TT_DeckWaterDownfloodDepth", self.tuning.DownfloodDepth)
	setAttribute(root, "TT_DeckWaterMaxScore", maxScore)
	setAttribute(root, "TT_DeckWaterOvertopped", overtoppedAny == true)
	setAttribute(root, "TT_DeckWaterDownflood", bilge)
	setAttribute(root, "TT_DeckFloodingRate", floodingRate or 0)
	setAttribute(root, "TT_DeckWaterDownfloodTotal", self.downfloodTotal)
	setAttribute(root, "TT_DeckWaterHatchesSecured", hatchesSecured == true)
	setAttribute(root, "TT_DeckWaterWatchdog", self._watchdogTripped == true)
	setAttribute(root, "TT_DeckWaterSamples", samples)
	for i, sector in ipairs(self.sectors) do
		local name = sector.name
		setAttribute(root, "TT_DeckWater_" .. name, self.volumes[i])
		setAttribute(root, "TT_DeckWaterCapacity_" .. name, sector.capacity)
		setAttribute(root, "TT_DeckWaterArea_" .. name, sector.area)
		setAttribute(root, "TT_DeckWaterScore_" .. name, self._scores[i])
	end
	local dbg = self:_getPoolDebug()
	if dbg ~= nil then
		setAttribute(dbg, "TT_DeckWaterVolume", totals.Total)
		setAttribute(dbg, "TT_DeckWaterDepth", totals.Depth)
		setAttribute(dbg, "TT_DeckWaterMaxScore", maxScore)
		setAttribute(dbg, "TT_DeckWaterOvertopped", overtoppedAny == true)
		setAttribute(dbg, "TT_DeckWaterDownfloodTotal", self.downfloodTotal)
		setAttribute(dbg, "TT_DeckWaterSamples", samples)
		setAttribute(dbg, "TT_DeckWaterMs", self.lastStepMs)
		setAttribute(dbg, "TT_DeckWaterWatchdog", self._watchdogTripped == true)
	end
end

function ShipDeckWaterController:reset()
	for i, sector in ipairs(self.sectors) do
		self.volumes[i] = 0
		self._scores[i] = 0
		self._downfloodScratch[i] = 0
		self._overtoppedActive[i] = false
		self._overtoppedUntil[i] = -math.huge
		self:_applySectorForce(i, sector, 0, Vector3.zero)
	end
	self._watchdogTripped = false
	self._watchdogReason = nil
	self._watchdogFails = 0
	self._accum = 0
	self.lastDownflood = 0
	self.downfloodTotal = 0
	local stats = self.stats
	stats.totalVolume = 0
	stats.portVolume = 0
	stats.starboardVolume = 0
	stats.bowVolume = 0
	stats.aftVolume = 0
	stats.depth = 0
	stats.maxScore = 0
	stats.overtopped = false
	stats.hatchesSecured = self:_isHatchesSecured()
	stats.downflood = 0
	stats.downfloodTotal = 0
	stats.watchdogTripped = false
	stats.failures = 0
	self:_publishQA(ShipDeckWaterController.computeDeckTotals(self.sectors, self.volumes), 0, false, stats.hatchesSecured, 0, 0)
end

function ShipDeckWaterController:_update(dt)
	local root = self.root
	if root == nil then
		return
	end
	local cf = root.CFrame
	if cf == nil then
		return
	end
	local ws = self.ws
	local now = nil
	if ws ~= nil then
		local ok, t = pcall(function()
			return ws:GetServerTimeNow()
		end)
		if ok then
			now = finiteNum(t, nil)
		end
	end
	if now == nil then
		now = os.clock()
	end
	local dtSafe = clampNum(finiteNum(dt, 0), 0, self.maxUpdateDt)
	local gravity = self:_resolveGravity()
	local gravityLocal = ShipDeckWaterController.effectiveGravityLocal(cf, gravity, gravity * self.maxGravityScale)
	local hatchesSecured = self:_isHatchesSecured()
	local sampler = self.sampler
	local rho = self.density
	local n = #self.sectors
	local maxScore = 0
	local overtoppedAny = false
	local totalInflow = 0
	local weatherInflowScale = ShipDeckWaterController.weatherInflowScale(ws)

	for i = 1, n do
		local sector = self.sectors[i]
		local probeWorld = cf:PointToWorldSpace(sector.probeLocal)
		local railTopY = probeWorld.Y
		local waterHeight = railTopY
		local inwardSpeed = 0
		local breaking = 0
		local compression = 0
		local validSample = false
		if sampler ~= nil and type(sampler.sample) == "function" then
			local scratch = self._samples[i]
			local ok, sample = pcall(sampler.sample, probeWorld, now, scratch)
			if ok and type(sample) == "table" and sample.Valid ~= false then
				waterHeight = finiteNum(sample.Height, railTopY)
				validSample = true
				breaking = clamp01(finiteNum(sample.Breaking, 0))
				compression = clamp01(finiteNum(sample.Compression, 0))
				local waterVx, waterVz = 0, 0
				local waterVel = sample.Velocity
				if isVector3(waterVel) then
					waterVx, waterVz = waterVel.X, waterVel.Z
				end
				local hullVx, hullVz = 0, 0
				local gotHull = false
				if root.GetVelocityAtPosition ~= nil then
					local okV, hv = pcall(function()
						return root:GetVelocityAtPosition(probeWorld)
					end)
					if okV and isVector3(hv) then
						hullVx, hullVz = hv.X, hv.Z
						gotHull = true
					end
				end
				if not gotHull then
					local av = root.AssemblyLinearVelocity
					if isVector3(av) then
						hullVx, hullVz = av.X, av.Z
					end
				end
				local relX, relZ = waterVx - hullVx, waterVz - hullVz
				if sector.inwardLocal.Magnitude > 0.5 then
					local inwardWorld = cf:VectorToWorldSpace(sector.inwardLocal)
					local ix, iz = inwardWorld.X, inwardWorld.Z
					local imag = math.sqrt(ix * ix + iz * iz)
					if imag > 1e-4 then
						ix /= imag
						iz /= imag
						inwardSpeed = relX * ix + relZ * iz
					end
				else
					inwardSpeed = math.sqrt(relX * relX + relZ * relZ)
				end
				inwardSpeed = clampNum(inwardSpeed, 0, self.maxInwardSpeed)
			end
		end

		local score = 0
		if validSample and waterHeight - railTopY > DEFAULTS.OvertoppedDepth then
			score = ShipDeckWaterController.greenWaterScore(waterHeight, railTopY, inwardSpeed, breaking, compression)
		end
		self._scores[i] = score
		if score > maxScore then
			maxScore = score
		end

		-- Edge-triggered one-shot overtopping event with hysteresis + cooldown.
		if score >= self.overtoppedThreshold then
			if not self._overtoppedActive[i] and now >= self._overtoppedUntil[i] then
				self._overtoppedActive[i] = true
				self._overtoppedUntil[i] = now + self.overtoppedCooldown
				self:_fireOvertopped(sector, score, inwardSpeed)
			end
		elseif self._overtoppedActive[i] and score <= self.overtoppedRelease then
			self._overtoppedActive[i] = false
		end
		if self._overtoppedActive[i] then
			overtoppedAny = true
		end

		local vol = self.volumes[i]
		local inflow = ShipDeckWaterController.computeInflow(sector.area, score, inwardSpeed, dtSafe, self.tuning) * weatherInflowScale
		totalInflow += inflow
		vol = ShipDeckWaterController.accumulateVolume(vol, sector.capacity, inflow)
		local drainOpts = self._drainOpts
		drainOpts.Depth = if sector.area > 0 then vol / sector.area else 0
		vol = ShipDeckWaterController.drainVolume(vol, dtSafe, self.drainRate, drainOpts)
		if vol < 1e-4 then
			vol = 0
		end
		self.volumes[i] = clampNum(vol, 0, sector.capacity)
	end

	-- Internal flow toward the low side (volume conserving).
	local nextVolumes = ShipDeckWaterController.applyInternalFlow(
		self.volumes,
		self.sectors,
		gravityLocal,
		dtSafe,
		self.flowOpts,
		self._flowScratch
	)
	for i = 1, n do
		self.volumes[i] = nextVolumes[i]
	end

	-- Downflood: evaluate LOCAL sector depth (not global average) above the
	-- hatch threshold, then subtract the volume that actually reached the
	-- bilge from the wet sectors so water is never both deck weight and bilge.
	local downfloodRequests = self._downfloodScratch
	local downfloodRequested = 0
	local threshold = math.max(0.01, finiteNum(self.tuning.DownfloodDepth, DEFAULTS.DownfloodDepth))
	if hatchesSecured then
		for i = 1, n do
			downfloodRequests[i] = 0
		end
	else
		for i = 1, n do
			downfloodRequests[i] = 0
			local sector = self.sectors[i]
			local area = math.max(0.01, finiteNum(sector.area, 0))
			local vol = self.volumes[i]
			local excess = vol - threshold * area
			if excess > 0 then
				local b = ShipDeckWaterController.computeDownflood(vol, area, false, dtSafe, self.tuning)
				if b > excess then
					b = excess
				end
				if b > 0 then
					downfloodRequests[i] = b
					downfloodRequested += b
				end
			end
		end
		local maxDownflood = math.max(0, finiteNum(self.tuning.DownfloodRate, DEFAULTS.DownfloodRate)) * dtSafe
		if downfloodRequested > maxDownflood and downfloodRequested > 0 then
			local scale = maxDownflood / downfloodRequested
			for i = 1, n do
				downfloodRequests[i] *= scale
			end
			downfloodRequested = maxDownflood
		end
	end
	local appliedDownflood = 0
	if downfloodRequested > 0 and dtSafe > 0 then
		local damage = self.shipDamage
		if damage == nil and self.getShipDamage ~= nil then
			pcall(function()
				damage = self.getShipDamage()
			end)
			if damage ~= nil then
				self.shipDamage = damage
			end
		end
		if damage ~= nil and damage.AddBilgeWater ~= nil then
			local okAdd, added = pcall(damage.AddBilgeWater, damage, downfloodRequested)
			if okAdd then
				appliedDownflood = math.max(0, finiteNum(added, downfloodRequested))
				if appliedDownflood > downfloodRequested then
					appliedDownflood = downfloodRequested
				end
				if appliedDownflood > 0 then
					self.downfloodTotal += appliedDownflood
					local scale = appliedDownflood / downfloodRequested
					for i = 1, n do
						local remove = downfloodRequests[i] * scale
						if remove > 0 then
							local vol = self.volumes[i] - remove
							if vol < 0 then
								vol = 0
							end
							self.volumes[i] = vol
						end
					end
				end
			end
		end
	end
	for i = 1, n do
		downfloodRequests[i] = 0
	end
	self.lastDownflood = appliedDownflood
	local floodingRate = if dtSafe > 0 then appliedDownflood / dtSafe else 0
	local totals = ShipDeckWaterController.computeDeckTotals(self.sectors, self.volumes)

	-- Persistent force applications (world-down weight at sector centers).
	for i = 1, n do
		local sector = self.sectors[i]
		local vol = self.volumes[i]
		local depth = if sector.area > 0 then clampNum(vol / sector.area, 0, self.maxDeckDepth) else 0
		local force = ShipDeckWaterController.weightForceVector(vol, rho, gravity)
		self:_applySectorForce(i, sector, depth, force)
	end

	local stats = self.stats
	stats.totalVolume = totals.Total
	stats.portVolume = totals.Port
	stats.starboardVolume = totals.Starboard
	stats.bowVolume = totals.Bow
	stats.aftVolume = totals.Aft
	stats.depth = totals.Depth
	stats.maxScore = maxScore
	stats.overtopped = overtoppedAny
	stats.hatchesSecured = hatchesSecured
	stats.downflood = appliedDownflood
	stats.downfloodTotal = self.downfloodTotal
	stats.samples += n
	stats.updates += 1
	stats.lastInflow = totalInflow
	stats.failures = self._watchdogFails
	self:_publishQA(totals, maxScore, overtoppedAny, hatchesSecured, appliedDownflood, floodingRate)
end

--- Deterministic bounded step (also used by the 10 Hz Heartbeat driver and
--- tests).  Wrapped in a pcall + elapsed-time watchdog.
function ShipDeckWaterController:step(dt)
	if self._destroyed then
		return
	end
	if not self._enabled then
		return
	end
	if self._watchdogTripped then
		self:_zeroForces()
		return
	end
	local startClock = os.clock()
	local ok, err = pcall(function()
		self:_update(dt)
	end)
	local elapsedMs = (os.clock() - startClock) * 1000
	if elapsedMs ~= elapsedMs or elapsedMs < 0 or elapsedMs == math.huge then
		elapsedMs = 0
	end
	self.lastStepMs = elapsedMs
	self.stats.lastStepMs = elapsedMs
	if not ok then
		self._watchdogFails += 1
		self.lastError = tostring(err)
		self.stats.failures = self._watchdogFails
		self:_zeroForces()
		if self._watchdogFails >= self.watchdogTripCount then
			self:_tripWatchdog("error")
		end
		return
	end
	if elapsedMs > self.maxStepMs then
		self._watchdogFails += 1
		self.stats.failures = self._watchdogFails
		if self._watchdogFails >= self.watchdogTripCount then
			self:_tripWatchdog("over_budget")
		end
	else
		self._watchdogFails = 0
		self.stats.failures = 0
	end
end

function ShipDeckWaterController:_onHeartbeat(dt)
	local frameDt = math.clamp(finiteNum(dt, 0), 0, 0.5)
	self._accum += frameDt
	local interval = 1 / self.updateHz
	if self._accum + 1e-6 < interval then
		return
	end
	local stepDt = math.min(self._accum, self.maxUpdateDt)
	self._accum = 0
	self:step(stepDt)
end

function ShipDeckWaterController:start()
	if self._destroyed or self._conn ~= nil then
		return
	end
	self:_ensureRemote()
	local RunService = self.opts.runService or resolveService("RunService")
	if RunService == nil or RunService.Heartbeat == nil then
		return
	end
	self._conn = RunService.Heartbeat:Connect(function(dt)
		self:_onHeartbeat(dt)
	end)
end

function ShipDeckWaterController:stop()
	if self._conn ~= nil then
		pcall(function()
			self._conn:Disconnect()
		end)
		self._conn = nil
	end
	self._accum = 0
	self:_zeroForces()
end

function ShipDeckWaterController:destroy()
	if self._destroyed then
		return
	end
	self:stop()
	self._destroyed = true
	for _, sector in ipairs(self.sectors) do
		sector.attachment = nil
		sector.vectorForce = nil
	end
	local root = self.root
	if root ~= nil and self.useInstances then
		for _, sector in ipairs(self.sectors) do
			local forceName = "DeckWaterForce_" .. sector.name
			local attName = "DeckWaterSector_" .. sector.name
			pcall(function()
				local vf = root:FindFirstChild(forceName)
				if vf ~= nil then
					vf:Destroy()
				end
			end)
			pcall(function()
				local att = root:FindFirstChild(attName)
				if att ~= nil then
					att:Destroy()
				end
			end)
		end
	end
	setAttribute(root, "TT_DeckWaterVolume", 0)
	setAttribute(root, "TT_DeckWaterOvertopped", false)
	setAttribute(root, "TT_DeckWaterMaxScore", 0)
end

return ShipDeckWaterController
