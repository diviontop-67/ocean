--!nonstrict
--[[
WaterSurfaceSampler - single source of truth for ship / VFX / camera water
queries across the cave still pool and the open storm ocean.

Two regions share one smooth spatial transition band at the waterfall gate:
  signedDistance(worldPos) = (worldPos - gatePos):Dot(gateLook)
  alpha = smoothstep(0, transitionLength, signedDistance)
    alpha <= 0 : cave still water (flat caveWaterY, +Y normal, zero velocity)
    0 < alpha < 1 : smooth blend of still + ocean (bow enters ocean before stern)
    alpha >= 1 : full storm ocean sample

Ocean sampling uses OceanWaves.getSurfaceState once per sample with the
configured waveSet (which already applies timeScale internally exactly once),
adding configured meanWaterLevel and currentVelocity once.  Pass the RAW shared
clock (workspace:GetServerTimeNow()) to sample/sampleOcean;
getWavePhase(time) returns the effective scaled wave time (time * timeScale)
for diagnostics/QA.  Passing an already-scaled time to OceanWaves would apply
timeScale twice - never do that.

When Workspace:GetAttribute("WaveDebugMode") is active, ocean samples come
from WaveDebug.sample instead of the live wave field.

API:
  configure(opts) / reset()
  getRegionBlend(worldPos) / getOceanBlend(worldPos)
  signedDistance(worldPos)
  sample(worldPos, time?, out?) -> SurfaceSample
  sampleOcean(worldPos, time?, out?) -> SurfaceSample
  getMeanWaterLevel() / getWavePhase(time)
  getCurrentVelocity() / setCurrentVelocity(v)
  isCaveRegion(worldPos)
  Blend(still, ocean, alpha, out?)        (pure helper)
  computeRegionBlend(worldPos, gatePos, gateLook, transitionLength) (pure)
]]

local WaterSurfaceSampler = {}

local OceanWaves = nil
local WaveDebug = nil
do
	local function sibling(name)
		local ok, mod = pcall(function()
			if script ~= nil and script.Parent ~= nil then
				return require(script.Parent:WaitForChild(name, 2))
			end
			return require("./" .. name)
		end)
		if ok and type(mod) == "table" then
			return mod
		end
		return nil
	end
	OceanWaves = sibling("OceanWaves")
	WaveDebug = sibling("WaveDebug")
end
assert(OceanWaves ~= nil, "WaterSurfaceSampler requires OceanWaves")

local DEFAULT_GATE_POSITION = Vector3.new(-420, 0, 270)
local DEFAULT_GATE_LOOK = Vector3.new(0, 0, -1)
local DEFAULT_TRANSITION_LENGTH = 20.0
local DEFAULT_CAVE_WATER_Y = 0.0
local DEFAULT_MEAN_WATER_LEVEL = 0.0
local Y_AXIS = Vector3.new(0, 1, 0)
local ZERO = Vector3.new(0, 0, 0)

local state = {
	configured = false,
	waveSet = nil,
	gateCFrame = nil,
	gatePosition = DEFAULT_GATE_POSITION,
	gateLook = DEFAULT_GATE_LOOK,
	caveWaterY = DEFAULT_CAVE_WATER_Y,
	transitionLength = DEFAULT_TRANSITION_LENGTH,
	meanWaterLevel = DEFAULT_MEAN_WATER_LEVEL,
	currentVelocity = ZERO,
	-- Optional finite tunnel corridor mask. nil = legacy infinite half-space cave.
	corridorHalfWidth = nil,
	corridorOuterHalfWidth = nil,
	corridorLength = nil,
}

local blendOceanScratch = {}
local oceanSurfaceScratch = OceanWaves.newSampleTable()
local blendStill = {
	Height = DEFAULT_CAVE_WATER_Y,
	Normal = Y_AXIS,
	Velocity = ZERO,
	Breaking = 0,
	BreakingPotential = 0,
	FoamMask = 0,
	Compression = 0,
	Valid = true,
}

local function clamp01(v)
	if v < 0 then return 0 elseif v > 1 then return 1 end
	return v
end

local function smooth01(value)
	local t = clamp01(value)
	return t * t * (3.0 - 2.0 * t)
end

local function nowSeconds()
	if workspace ~= nil and type(workspace.GetServerTimeNow) == "function" then
		local ok, value = pcall(function()
			return workspace:GetServerTimeNow()
		end)
		if ok and type(value) == "number" then
			return value
		end
	end
	if workspace ~= nil and type(workspace.GetServerTimeNow) == "function" then
		local ok, value = pcall(function()
			return workspace:GetServerTimeNow()
		end)
		if ok and type(value) == "number" then
			return value
		end
	end
	return 0.0
end

local function copyStill(result, caveWaterY, valid)
	result.Height = caveWaterY
	result.Normal = Y_AXIS
	result.Velocity = ZERO
	result.Breaking = 0
	result.BreakingPotential = 0
	result.FoamMask = 0
	result.Compression = 0
	result.Valid = valid ~= false
	return result
end

function WaterSurfaceSampler.configure(options)
	options = options or {}
	if options.waveSet ~= nil then
		state.waveSet = options.waveSet
	end
	if options.gateCFrame ~= nil then
		state.gateCFrame = options.gateCFrame
		state.gatePosition = options.gateCFrame.Position
		local look = options.gateCFrame.LookVector
		if look.Magnitude > 1.0e-6 then
			state.gateLook = look.Unit
		else
			state.gateLook = DEFAULT_GATE_LOOK
		end
	else
		if options.gatePosition ~= nil then
			state.gatePosition = options.gatePosition
			state.gateCFrame = nil
		end
		if options.gateLook ~= nil then
			local look = options.gateLook
			if look.Magnitude > 1.0e-6 then
				state.gateLook = look.Unit
			else
				state.gateLook = DEFAULT_GATE_LOOK
			end
		end
	end
	if type(options.caveWaterY) == "number" then
		state.caveWaterY = options.caveWaterY
	end
	if type(options.transitionLength) == "number" then
		state.transitionLength = math.max(options.transitionLength, 1.0e-4)
	end
	if type(options.meanWaterLevel) == "number" then
		state.meanWaterLevel = options.meanWaterLevel
	end
	if options.currentVelocity ~= nil then
		state.currentVelocity = options.currentVelocity
	end
	if type(options.corridorHalfWidth) == "number" then
		state.corridorHalfWidth = math.max(options.corridorHalfWidth, 0)
		if type(options.corridorOuterHalfWidth) == "number" then
			state.corridorOuterHalfWidth = math.max(options.corridorOuterHalfWidth, state.corridorHalfWidth + 1e-3)
		else
			state.corridorOuterHalfWidth = state.corridorHalfWidth + 18
		end
		state.corridorLength = if type(options.corridorLength) == "number"
			then math.max(options.corridorLength, 1)
			else 220
	end
	state.configured = true
	return state.waveSet
end

function WaterSurfaceSampler.reset()
	state.configured = false
	state.waveSet = nil
	state.gateCFrame = nil
	state.gatePosition = DEFAULT_GATE_POSITION
	state.gateLook = DEFAULT_GATE_LOOK
	state.caveWaterY = DEFAULT_CAVE_WATER_Y
	state.transitionLength = DEFAULT_TRANSITION_LENGTH
	state.meanWaterLevel = DEFAULT_MEAN_WATER_LEVEL
	state.currentVelocity = ZERO
	state.corridorHalfWidth = nil
	state.corridorOuterHalfWidth = nil
	state.corridorLength = nil
end

-- Pure shared transition function (same formula used by the renderer).
-- Without corridor args this is the legacy half-space (everything behind the
-- portal is cave). With a finite corridor (width around the tunnel axis and
-- length behind the portal), only the tunnel interior is still water; the open
-- ocean to the sides and behind the tunnel stays live waves.
function WaterSurfaceSampler.computeRegionBlend(worldPos, gatePosition, gateLook, transitionLength, corridorHalfWidth, corridorOuterHalfWidth, corridorLength)
	local dx = worldPos.X - gatePosition.X
	local dy = worldPos.Y - gatePosition.Y
	local dz = worldPos.Z - gatePosition.Z
	local along = dx * gateLook.X + dy * gateLook.Y + dz * gateLook.Z
	local span = math.max(if type(transitionLength) == "number" then transitionLength else DEFAULT_TRANSITION_LENGTH, 1.0e-4)
	local oceanAlong = smooth01(along / span)
	if type(corridorHalfWidth) ~= "number" then
		return oceanAlong
	end
	local inner = math.max(corridorHalfWidth, 0)
	local outer = math.max(if type(corridorOuterHalfWidth) == "number" then corridorOuterHalfWidth else inner + 18, inner + 1e-3)
	local depth = math.max(if type(corridorLength) == "number" then corridorLength else 220, 1)
	-- Lateral distance from the tunnel longitudinal axis (perpendicular to gate look in XZ).
	local rx, rz = -gateLook.Z, gateLook.X
	local rmag = math.sqrt(rx * rx + rz * rz)
	if rmag > 1e-6 then
		rx /= rmag
		rz /= rmag
	else
		rx, rz = 1, 0
	end
	local lateral = math.abs(dx * rx + dz * rz)
	local outsideLateral = smooth01((lateral - inner) / (outer - inner))
	local caveLong = if along <= 0
		then (if along >= -depth then 1 else 0)
		else (1 - oceanAlong)
	local caveMask = (1 - outsideLateral) * caveLong
	return clamp01(1 - caveMask)
end

function WaterSurfaceSampler.signedDistance(worldPos)
	local gp = state.gatePosition
	local gl = state.gateLook
	return (worldPos.X - gp.X) * gl.X + (worldPos.Y - gp.Y) * gl.Y + (worldPos.Z - gp.Z) * gl.Z
end

function WaterSurfaceSampler.getRegionBlend(worldPos)
	return WaterSurfaceSampler.computeRegionBlend(
		worldPos,
		state.gatePosition,
		state.gateLook,
		state.transitionLength,
		state.corridorHalfWidth,
		state.corridorOuterHalfWidth,
		state.corridorLength
	)
end

WaterSurfaceSampler.getOceanBlend = WaterSurfaceSampler.getRegionBlend

function WaterSurfaceSampler.isCaveRegion(worldPos)
	return WaterSurfaceSampler.getRegionBlend(worldPos) <= 0
end

function WaterSurfaceSampler.getMeanWaterLevel()
	return state.meanWaterLevel
end

-- Effective scaled wave time: raw shared time * configured waveSet.timeScale.
-- OceanWaves applies this same multiplier internally, so pass RAW time to
-- sample/sampleOcean and use this helper only for diagnostics or display.
function WaterSurfaceSampler.getWavePhase(time)
	local raw = if type(time) == "number" then time else nowSeconds()
	local ws = state.waveSet
	local scale = if ws ~= nil and ws.config ~= nil then (tonumber(ws.config.timeScale) or 1.0) else 1.0
	return raw * scale
end

function WaterSurfaceSampler.getCurrentVelocity()
	return state.currentVelocity
end

function WaterSurfaceSampler.setCurrentVelocity(velocity)
	state.currentVelocity = if velocity ~= nil then velocity else ZERO
	return state.currentVelocity
end

-- Pure still/ocean blend used by sample() and tests.
function WaterSurfaceSampler.Blend(still, ocean, alpha, out)
	local result = out or {}
	local a = if type(alpha) == "number" then clamp01(alpha) else 0.0
	local stillValid = still == nil or still.Valid ~= false
	if a <= 0.0 or ocean == nil or ocean.Valid == false then
		if still ~= nil then
			result.Height = still.Height or 0
			result.Normal = still.Normal or Y_AXIS
			result.Velocity = still.Velocity or ZERO
			result.Breaking = still.Breaking or 0
			result.BreakingPotential = still.BreakingPotential or still.Breaking or 0
			result.FoamMask = still.FoamMask or 0
			result.Compression = still.Compression or 0
		else
			result.Height = state.caveWaterY
			result.Normal = Y_AXIS
			result.Velocity = ZERO
			result.Breaking = 0
			result.BreakingPotential = 0
			result.FoamMask = 0
			result.Compression = 0
		end
		result.Valid = stillValid
		return result
	end
	if a >= 1.0 then
		result.Height = ocean.Height or 0
		result.Normal = ocean.Normal or Y_AXIS
		result.Velocity = ocean.Velocity or ZERO
		result.Breaking = ocean.Breaking or 0
		result.BreakingPotential = ocean.BreakingPotential or ocean.Breaking or 0
		result.FoamMask = ocean.FoamMask or 0
		result.Compression = ocean.Compression or 0
		result.Valid = ocean.Valid ~= false
		return result
	end

	local stillHeight = if still ~= nil and still.Height ~= nil then still.Height else state.caveWaterY
	local stillNormal = if still ~= nil and still.Normal ~= nil then still.Normal else Y_AXIS
	local stillVelocity = if still ~= nil and still.Velocity ~= nil then still.Velocity else ZERO
	local oceanNormal = ocean.Normal or Y_AXIS
	local normal = stillNormal:Lerp(oceanNormal, a)
	if normal.Magnitude < 1.0e-4 then
		normal = Y_AXIS
	else
		normal = normal.Unit
	end
	local stillVelocityVec = stillVelocity
	local oceanVelocityVec = ocean.Velocity or ZERO
	result.Height = stillHeight + ((ocean.Height or stillHeight) - stillHeight) * a
	result.Normal = normal
	result.Velocity = stillVelocityVec:Lerp(oceanVelocityVec, a)
	result.Breaking = (ocean.Breaking or 0) * a
	result.BreakingPotential = (ocean.BreakingPotential or ocean.Breaking or 0) * a
	result.FoamMask = (ocean.FoamMask or 0) * a
	result.Compression = (ocean.Compression or 0) * a
	result.Valid = stillValid and ocean.Valid ~= false
	return result
end

-- Full ocean sample at world XZ.  time is the RAW shared clock.
function WaterSurfaceSampler.sampleOcean(worldPos, time, out)
	local result = out or {}
	local rawTime = if type(time) == "number" then time else nowSeconds()
	local waveSet = state.waveSet

	-- Developer debug modes replace the live ocean field when active.
	if WaveDebug ~= nil and WaveDebug.isActive() then
		WaveDebug.sample(worldPos, rawTime, waveSet, nil, result)
		result.Height = (result.Height or 0.0) + state.meanWaterLevel
		local velocity = result.Velocity or ZERO
		result.Velocity = velocity + state.currentVelocity
		result.Breaking = result.Breaking or 0
		result.BreakingPotential = result.BreakingPotential or result.Breaking
		result.FoamMask = result.FoamMask or 0
		result.Compression = result.Compression or 0
		result.Valid = true
		return result
	end

	if waveSet == nil then
		-- Ocean-only invalid: still-shaped values but Valid=false.
		return copyStill(result, state.caveWaterY, false)
	end

	-- One inversion + one fused evaluate; add global level/current exactly once.
	local info = OceanWaves.getSurfaceState(
		waveSet,
		worldPos.X,
		worldPos.Z,
		rawTime,
		nil,
		oceanSurfaceScratch
	)
	local normal = info.normal
	if normal == nil or normal.Magnitude < 1.0e-5 then
		normal = Y_AXIS
	else
		normal = normal.Unit
	end
	local breaking = info.breaking or 0.0
	local velocity = info.velocity or ZERO
	result.Height = (info.y or 0.0) + state.meanWaterLevel
	result.Normal = normal
	result.Velocity = velocity + state.currentVelocity
	result.Breaking = breaking
	result.BreakingPotential = breaking
	result.FoamMask = clamp01(info.foamMask or 0.0)
	result.Compression = clamp01(1.0 - (info.jacobian or 1.0))
	result.Valid = true
	return result
end

-- Region-aware sample at world XZ (position.Y is ignored for the blend; the
-- gate plane signed distance uses the world position).
function WaterSurfaceSampler.sample(worldPos, time, out)
	local result = out or {}
	local alpha = WaterSurfaceSampler.getRegionBlend(worldPos)
	if alpha <= 0.0 then
		return copyStill(result, state.caveWaterY, true)
	end
	if alpha >= 1.0 then
		local oceanSample = WaterSurfaceSampler.sampleOcean(worldPos, time, result)
		if oceanSample.Valid == false then
			return copyStill(result, state.caveWaterY, true)
		end
		return oceanSample
	end

	local ocean = WaterSurfaceSampler.sampleOcean(worldPos, time, blendOceanScratch)
	if ocean.Valid == false then
		return copyStill(result, state.caveWaterY, true)
	end
	blendStill.Height = state.caveWaterY
	return WaterSurfaceSampler.Blend(blendStill, ocean, alpha, result)
end

-- Expose configured state for diagnostics (read-only copy).
function WaterSurfaceSampler.getConfig()
	return {
		configured = state.configured,
		waveSet = state.waveSet,
		gatePosition = state.gatePosition,
		gateLook = state.gateLook,
		caveWaterY = state.caveWaterY,
		transitionLength = state.transitionLength,
		meanWaterLevel = state.meanWaterLevel,
		currentVelocity = state.currentVelocity,
		corridorHalfWidth = state.corridorHalfWidth,
		corridorOuterHalfWidth = state.corridorOuterHalfWidth,
		corridorLength = state.corridorLength,
	}
end

return WaterSurfaceSampler
