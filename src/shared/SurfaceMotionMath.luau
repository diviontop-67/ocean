--!strict
--[[
SurfaceMotionMath - pure, allocation-light math for floating surface props
(cargo rafts, lifeboats, fish shoals). No services or instances are touched so
the same module runs on the server, the client and Lune tests.

Conventions (same as ShipConfig):
  local forward = -Z, local starboard = +X, local up = +Y
  yaw   rotates around +Y
  pitch rotates around local +X: positive pitch RAISES the bow (-Z)
  roll  rotates around local +Z: positive roll RAISES starboard (+X)

API:
  solveFloatPose(centerPos, yaw, probes, samples, length, beam, waterlineOffset)
    -> { CFrame, Position, Yaw, Pitch, Roll, WaterHeight,
         BowHeight, SternHeight, PortHeight, StarboardHeight }
  deterministicDrift(seed, elapsed, windXZ, windage, current, wanderAmp) -> Vector3
  smoothPoseAlpha(dt, response) -> number in [0, 1]

solveFloatPose details:
  * centerPos : Vector3 XZ anchor of the prop (its Y is only used when no
    water samples are supplied).
  * yaw       : radians.
  * probes    : optional table of probe positions (world or local) keyed
    Bow/Stern/Port/Starboard (lowercase also accepted). Only the separation
    along the yaw forward/right axes is used, so either local offsets or
    world-space sample positions work. Missing/degenerate probes fall back to
    length/beam.
  * samples   : table keyed like probes; each value is a raw height number or
    a WaterSurfaceSampler sample table with .Height.
  * length/beam : model dimensions used for default probes and lever fallback.
  * waterlineOffset : vertical offset added to the sampled mean water height
    (positive lifts the model origin above the waterline).

All inputs are finite-guarded and pitch/roll are clamped to MAX_PITCH/MAX_ROLL,
so the returned pose is always finite.
]]

local SurfaceMotionMath = {}

local TWO_PI = math.pi * 2
local MIN_LEVER = 0.05
local DEFAULT_LENGTH = 2.0
local DEFAULT_BEAM = 1.0
local MAX_LENGTH = 200.0
local MAX_BEAM = 200.0
local MAX_SAMPLE_HEIGHT = 500.0
local MAX_WATERLINE_OFFSET = 100.0
local MAX_POSITION_Y = 1000.0
local MAX_DRIFT = 1.0e6
local MAX_DRIFT_TIME = 86400.0
local MAX_WIND = 100.0
local MAX_WINDAGE = 10.0
local MAX_CURRENT = 50.0
local MAX_WANDER = 50.0
local ZERO = Vector3.new(0, 0, 0)

local MAX_PITCH = math.rad(14)
local MAX_ROLL = math.rad(18)

SurfaceMotionMath.MAX_PITCH = MAX_PITCH
SurfaceMotionMath.MAX_ROLL = MAX_ROLL
SurfaceMotionMath.MAX_DRIFT_TIME = MAX_DRIFT_TIME
SurfaceMotionMath.MAX_DRIFT = MAX_DRIFT

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function finiteNumber(value: any, fallback: number): number
	if not isFiniteNumber(value) then
		return fallback
	end
	return value
end

local function clamp(value: number, lower: number, upper: number): number
	if value < lower then
		return lower
	elseif value > upper then
		return upper
	end
	return value
end

local function coerceVector3(value: any): Vector3?
	if typeof(value) == "Vector3" then
		if isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z) then
			return value
		end
		return nil
	end
	if type(value) == "table" then
		local x = value.X
		local y = value.Y
		local z = value.Z
		if x == nil then x = value.x end
		if y == nil then y = value.y end
		if z == nil then z = value.z end
		if isFiniteNumber(x) and isFiniteNumber(y) and isFiniteNumber(z) then
			return Vector3.new(x, y, z)
		end
	end
	return nil
end

local function pick(tbl: any, upperName: string, lowerName: string): any
	if tbl == nil then
		return nil
	end
	local value = tbl[upperName]
	if value == nil then
		value = tbl[lowerName]
	end
	return value
end

local function readHeight(value: any): number?
	if isFiniteNumber(value) then
		return clamp(value, -MAX_SAMPLE_HEIGHT, MAX_SAMPLE_HEIGHT)
	end
	if type(value) == "table" then
		local height = value.Height
		if height == nil then
			height = value.height
		end
		if isFiniteNumber(height) then
			return clamp(height, -MAX_SAMPLE_HEIGHT, MAX_SAMPLE_HEIGHT)
		end
	end
	return nil
end

-- Park-Miller LCG (exact integer arithmetic inside double precision range).
local SEED_MOD = 2147483647
local function nextState(state: number): number
	return (state * 48271) % SEED_MOD
end

local function normalizeSeed(seed: any): number
	if type(seed) == "string" then
		local hash = 5381
		for i = 1, #seed do
			hash = (hash * 31 + string.byte(seed, i)) % SEED_MOD
		end
		return (hash % (SEED_MOD - 1)) + 1
	end
	local numeric = finiteNumber(seed, 0)
	local magnitude = math.floor(math.abs(numeric)) % (SEED_MOD - 1)
	return magnitude + 1
end

local function probeVector(probes: any, upperName: string, lowerName: string, fallback: Vector3): Vector3
	local value = pick(probes, upperName, lowerName)
	local parsed = coerceVector3(value)
	if parsed ~= nil then
		return parsed
	end
	return fallback
end

-- Solves a water-buoyant pose from bow/stern and port/starboard probes.
-- See module header for probe/sample shapes and sign conventions.
function SurfaceMotionMath.solveFloatPose(
	centerPos: any,
	yaw: any,
	probes: any,
	samples: any,
	length: any,
	beam: any,
	waterlineOffset: any
): any
	local center = coerceVector3(centerPos) or ZERO
	local yawSafe = finiteNumber(yaw, 0) % TWO_PI
	local lengthSafe = clamp(finiteNumber(length, DEFAULT_LENGTH), 0, MAX_LENGTH)
	local beamSafe = clamp(finiteNumber(beam, DEFAULT_BEAM), 0, MAX_BEAM)
	local offsetSafe = clamp(finiteNumber(waterlineOffset, 0), -MAX_WATERLINE_OFFSET, MAX_WATERLINE_OFFSET)
	if lengthSafe < MIN_LEVER then
		lengthSafe = DEFAULT_LENGTH
	end
	if beamSafe < MIN_LEVER then
		beamSafe = DEFAULT_BEAM
	end

	local probeTable = if type(probes) == "table" then probes else nil
	local sampleTable = if type(samples) == "table" then samples else nil
	local halfLength = lengthSafe * 0.5
	local halfBeam = beamSafe * 0.5

	local bowProbe = probeVector(probeTable, "Bow", "bow", Vector3.new(0, 0, -halfLength))
	local sternProbe = probeVector(probeTable, "Stern", "stern", Vector3.new(0, 0, halfLength))
	local portProbe = probeVector(probeTable, "Port", "port", Vector3.new(-halfBeam, 0, 0))
	local starboardProbe = probeVector(probeTable, "Starboard", "starboard", Vector3.new(halfBeam, 0, 0))

	local bowHeight = readHeight(pick(sampleTable, "Bow", "bow"))
	local sternHeight = readHeight(pick(sampleTable, "Stern", "stern"))
	local portHeight = readHeight(pick(sampleTable, "Port", "port"))
	local starboardHeight = readHeight(pick(sampleTable, "Starboard", "starboard"))

	local heightSum = 0
	local heightCount = 0
	if bowHeight ~= nil then
		heightSum += bowHeight
		heightCount += 1
	end
	if sternHeight ~= nil then
		heightSum += sternHeight
		heightCount += 1
	end
	if portHeight ~= nil then
		heightSum += portHeight
		heightCount += 1
	end
	if starboardHeight ~= nil then
		heightSum += starboardHeight
		heightCount += 1
	end
	local meanHeight = if heightCount > 0 then heightSum / heightCount else center.Y
	bowHeight = bowHeight or meanHeight
	sternHeight = sternHeight or meanHeight
	portHeight = portHeight or meanHeight
	starboardHeight = starboardHeight or meanHeight

	local forward = Vector3.new(-math.sin(yawSafe), 0, -math.cos(yawSafe))
	local right = Vector3.new(math.cos(yawSafe), 0, -math.sin(yawSafe))

	local pitchLever = (bowProbe - sternProbe):Dot(forward)
	if math.abs(pitchLever) < MIN_LEVER then
		pitchLever = lengthSafe
	end
	local rollLever = (starboardProbe - portProbe):Dot(right)
	if math.abs(rollLever) < MIN_LEVER then
		rollLever = beamSafe
	end

	local rawPitch = math.atan2((bowHeight :: number) - (sternHeight :: number), pitchLever)
	local rawRoll = math.atan2((starboardHeight :: number) - (portHeight :: number), rollLever)
	local pitch = clamp(finiteNumber(rawPitch, 0), -MAX_PITCH, MAX_PITCH)
	local roll = clamp(finiteNumber(rawRoll, 0), -MAX_ROLL, MAX_ROLL)

	local positionY = clamp(meanHeight + offsetSafe, -MAX_POSITION_Y, MAX_POSITION_Y)
	local position = Vector3.new(center.X, positionY, center.Z)
	local cframe = CFrame.new(position)
		* CFrame.Angles(0, yawSafe, 0)
		* CFrame.Angles(pitch, 0, 0)
		* CFrame.Angles(0, 0, roll)

	return {
		CFrame = cframe,
		Position = position,
		Yaw = yawSafe,
		Pitch = pitch,
		Roll = roll,
		WaterHeight = meanHeight,
		BowHeight = bowHeight,
		SternHeight = sternHeight,
		PortHeight = portHeight,
		StarboardHeight = starboardHeight,
	}
end

-- Deterministic XZ drift offset at elapsed seconds:
--   (windXZ * windage + current) * elapsed + bounded seeded wander
-- Wander is zero at elapsed 0 and capped by wanderAmp. Seed accepts numbers or
-- strings. All inputs are clamped/guarded so the result is always finite.
function SurfaceMotionMath.deterministicDrift(
	seed: any,
	elapsed: any,
	windXZ: any,
	windage: any,
	current: any,
	wanderAmp: any
): Vector3
	local t = clamp(finiteNumber(elapsed, 0), 0, MAX_DRIFT_TIME)
	local wind = coerceVector3(windXZ) or ZERO
	wind = Vector3.new(clamp(wind.X, -MAX_WIND, MAX_WIND), 0, clamp(wind.Z, -MAX_WIND, MAX_WIND))
	local windageSafe = clamp(finiteNumber(windage, 0), -MAX_WINDAGE, MAX_WINDAGE)
	local currentVec = coerceVector3(current) or ZERO
	currentVec = Vector3.new(
		clamp(currentVec.X, -MAX_CURRENT, MAX_CURRENT),
		0,
		clamp(currentVec.Z, -MAX_CURRENT, MAX_CURRENT)
	)
	local wander = clamp(math.abs(finiteNumber(wanderAmp, 0)), 0, MAX_WANDER)

	local driftX = (wind.X * windageSafe + currentVec.X) * t
	local driftZ = (wind.Z * windageSafe + currentVec.Z) * t

	if wander > 0 and t > 0 then
		local state = normalizeSeed(seed)
		local state1 = nextState(state)
		local state2 = nextState(state1)
		local state3 = nextState(state2)
		local state4 = nextState(state3)
		local phaseX = (state1 / SEED_MOD) * TWO_PI
		local phaseZ = (state2 / SEED_MOD) * TWO_PI
		local freqX = 0.22 + (state3 / SEED_MOD) * 0.26
		local freqZ = 0.27 + (state4 / SEED_MOD) * 0.26
		-- Subtract the t=0 value so wander starts at zero while staying smooth.
		driftX += (math.sin(t * freqX + phaseX) - math.sin(phaseX)) * wander
		driftZ += (math.cos(t * freqZ + phaseZ) - math.cos(phaseZ)) * wander
	end

	driftX = clamp(finiteNumber(driftX, 0), -MAX_DRIFT, MAX_DRIFT)
	driftZ = clamp(finiteNumber(driftZ, 0), -MAX_DRIFT, MAX_DRIFT)
	return Vector3.new(driftX, 0, driftZ)
end

-- Exponential smoothing alpha for a response rate in 1/s:
--   alpha = 1 - exp(-dt * response), clamped to [0, 1].
-- dt <= 0 or response <= 0 returns 0; non-finite inputs are guarded.
function SurfaceMotionMath.smoothPoseAlpha(dt: any, response: any): number
	local step = finiteNumber(dt, 0)
	local rate = finiteNumber(response, 0)
	if step <= 0 or rate <= 0 then
		return 0
	end
	step = math.min(step, 10)
	rate = math.min(rate, 60)
	local alpha = 1 - math.exp(-step * rate)
	if not isFiniteNumber(alpha) then
		return 1
	end
	return clamp(alpha, 0, 1)
end

return SurfaceMotionMath
