--!strict
--[[
OceanWaveTransport - pure, deterministic water-transport helpers shared by
ship drag, foam drift, floating debris and Lune tests. No Roblox services.

Three layers combine into totalSurfaceDrift:
  1. backgroundCurrent: a smooth, bounded, low-frequency field made from a
     prevailing drift plus two sinusoidal tidal components, attenuated with
     depth. Deterministic in (x, z, t).
  2. deepWaterStokesDrift: second-order Stokes mass transport per wave
     component in deep water:
         U_S = sum a^2 * omega_eff * k * exp(2kz) * direction
     with z = -depthBelowSurface <= 0 (attenuation only, never amplified),
     optional time scaling of omega, and a speed cap.
  3. bounded windage: a small surface drift derived from wind (or supplied
     directly), capped to a few studs/s.

Conventions match the ocean wave field:
  * lengths studs, time seconds, angles radians, Y up.
  * wave directions are horizontal; Vector2.x -> X and Vector2.y -> Z.
  * components accept either OceanWaves fields (amplitude, wavelength,
    angularFrequency, directionX, directionZ) or config fields
    (BaseAmplitude, Wavelength, AngularFrequency, Direction Vector2).
  * gravity = 35.02375 studs/s^2 (9.80665 m/s^2 at 0.28 m/stud) when a
    component omits angularFrequency.

API:
  deepWaterStokesDrift(components, depthBelowSurface, maxSpeed?, timeScale?)
  finiteDepthStokesDrift(components, waterDepth, depthBelowSurface?, maxSpeed?, timeScale?)
  backgroundCurrent(x, z, t, depth?, opts?)
  totalSurfaceDrift(x, z, t, depth, components, opts?)

All inputs are finite-guarded. Degenerate components are skipped; non-finite
coordinates fall back to 0; the returned vector is always finite and horizontal.
]]

local OceanWaveTransport = {}

local TWO_PI = 2.0 * math.pi
local GRAVITY = 35.02375
local EPSILON = 1.0e-9

local DEFAULT_MAX_STOKES_SPEED = 12.0
local DEFAULT_BACKGROUND_MAX_SPEED = 4.0
local DEFAULT_WINDAGE_MAX_SPEED = 1.5
local DEFAULT_DEPTH_SCALE = 24.0

OceanWaveTransport.GravityStudsPerSecond2 = GRAVITY
OceanWaveTransport.DEFAULT_MAX_STOKES_SPEED = DEFAULT_MAX_STOKES_SPEED
OceanWaveTransport.DEFAULT_BACKGROUND_MAX_SPEED = DEFAULT_BACKGROUND_MAX_SPEED
OceanWaveTransport.DEFAULT_WINDAGE_MAX_SPEED = DEFAULT_WINDAGE_MAX_SPEED
OceanWaveTransport.DEFAULT_DEPTH_SCALE = DEFAULT_DEPTH_SCALE

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function finiteNumber(value: any, fallback: number): number
	if isFiniteNumber(value) then
		return value
	end
	return fallback
end

local function clamp(value: number, lower: number, upper: number): number
	if value < lower then
		return lower
	elseif value > upper then
		return upper
	end
	return value
end

local function firstFinite(...: any): number?
	for index = 1, select("#", ...) do
		local value = select(index, ...)
		if isFiniteNumber(value) then
			return value
		end
	end
	return nil
end

local function isFiniteVector2(value: any): boolean
	return typeof(value) == "Vector2" and isFiniteNumber(value.X) and isFiniteNumber(value.Y)
end

local function isFiniteVector3(value: any): boolean
	return typeof(value) == "Vector3"
		and isFiniteNumber(value.X)
		and isFiniteNumber(value.Y)
		and isFiniteNumber(value.Z)
end

local function clampHorizontalSpeed(x: number, z: number, maxSpeed: number): (number, number)
	if not isFiniteNumber(x) or not isFiniteNumber(z) then
		return 0.0, 0.0
	end
	local speed = math.sqrt(x * x + z * z)
	if not isFiniteNumber(speed) or speed <= EPSILON then
		return 0.0, 0.0
	end
	if maxSpeed <= 0.0 then
		return 0.0, 0.0
	end
	if speed > maxSpeed then
		local scale = maxSpeed / speed
		return x * scale, z * scale
	end
	return x, z
end

-- Extract a horizontal direction from a component. Returns unit x, z or nil
-- for an explicitly degenerate direction. A component with no direction at all
-- defaults to +X.
local function componentDirection(component: any): (number?, number?)
	local dx: number? = nil
	local dz: number? = nil

	local vector = component.Direction
	if vector == nil then
		vector = component.direction
	end
	if vector == nil then
		vector = component.Dir
	end
	if vector == nil then
		vector = component.dir
	end
	if isFiniteVector2(vector) then
		dx = vector.X
		dz = vector.Y
	elseif isFiniteVector3(vector) then
		dx = vector.X
		dz = vector.Z
	elseif isFiniteNumber(vector) then
		dx = math.cos(vector)
		dz = math.sin(vector)
	end

	local explicitX = firstFinite(component.directionX, component.DirectionX, component.dirX, component.DirX)
	local explicitZ = firstFinite(component.directionZ, component.DirectionZ, component.dirZ, component.DirZ)
	if explicitX ~= nil then
		dx = explicitX
	end
	if explicitZ ~= nil then
		dz = explicitZ
	end

	if dx == nil and dz == nil then
		return 1.0, 0.0
	end
	local x = dx or 0.0
	local z = dz or 0.0
	local magnitude = math.sqrt(x * x + z * z)
	if not isFiniteNumber(magnitude) or magnitude <= EPSILON then
		return nil, nil
	end
	return x / magnitude, z / magnitude
end

local function componentAmplitude(component: any): number
	local value = firstFinite(
		component.amplitude,
		component.Amplitude,
		component.BaseAmplitude,
		component.baseAmplitude,
		component.a
	)
	if value == nil then
		return 0.0
	end
	return math.abs(value)
end

local function componentWavenumber(component: any, wavelengthFallback: number?): number
	local explicit = firstFinite(component.k, component.K, component.wavenumber, component.Wavenumber)
	if explicit ~= nil and explicit > 0.0 then
		return explicit
	end
	local wavelength = firstFinite(component.wavelength, component.Wavelength, component.lambda, component.Lambda)
	if wavelength == nil then
		wavelength = wavelengthFallback
	end
	if wavelength == nil or wavelength <= 0.0 then
		return 0.0
	end
	return TWO_PI / wavelength
end

local function componentOmega(component: any, k: number, finiteDepth: number?): number
	local explicit = firstFinite(
		component.angularFrequency,
		component.AngularFrequency,
		component.omega,
		component.Omega
	)
	if explicit ~= nil and explicit > 0.0 then
		return explicit
	end
	if k <= 0.0 then
		return 0.0
	end
	if finiteDepth ~= nil and finiteDepth > 0.0 then
		local kh = k * finiteDepth
		local tanhValue = if kh >= 20.0 then 1.0 else math.tanh(kh)
		return math.sqrt(GRAVITY * k * tanhValue)
	end
	return math.sqrt(GRAVITY * k)
end

local function applyDeepStokes(
	component: any,
	depth: number,
	timeScale: number,
	accumulatorX: number,
	accumulatorZ: number
): (number, number)
	if type(component) ~= "table" then
		return accumulatorX, accumulatorZ
	end
	local amplitude = componentAmplitude(component)
	if amplitude <= EPSILON then
		return accumulatorX, accumulatorZ
	end
	local k = componentWavenumber(component)
	if k <= EPSILON or not isFiniteNumber(k) then
		return accumulatorX, accumulatorZ
	end
	local omega = componentOmega(component, k, nil)
	if omega <= 0.0 or not isFiniteNumber(omega) then
		return accumulatorX, accumulatorZ
	end
	local dx, dz = componentDirection(component)
	if dx == nil or dz == nil then
		return accumulatorX, accumulatorZ
	end

	local omegaEffective = omega * timeScale
	if omegaEffective <= 0.0 or not isFiniteNumber(omegaEffective) then
		return accumulatorX, accumulatorZ
	end

	-- z <= 0 below mean water level; depth is clamped non-negative so the
	-- attenuation can never exceed 1 at the surface.
	local exponent = 2.0 * k * depth
	local attenuation = if exponent >= 700.0 then 0.0 else math.exp(-exponent)
	local speed = amplitude * amplitude * omegaEffective * k * attenuation
	if not isFiniteNumber(speed) or speed <= 0.0 then
		return accumulatorX, accumulatorZ
	end
	local nextX = accumulatorX + dx * speed
	local nextZ = accumulatorZ + dz * speed
	if not isFiniteNumber(nextX) or not isFiniteNumber(nextZ) then
		return accumulatorX, accumulatorZ
	end
	return nextX, nextZ
end

local function finiteDepthProfile(k: number, finiteDepth: number, depth: number): number
	local kh = k * finiteDepth
	if kh >= 20.0 then
		local exponent = 2.0 * k * depth
		return if exponent >= 700.0 then 0.0 else math.exp(-exponent)
	elseif kh <= 1.0e-6 then
		-- Shallow limit: cosh(2k(z+h)) ~= 1, 2 sinh^2(kh) ~= 2(kh)^2.
		local denom = 2.0 * k * k * finiteDepth * finiteDepth
		return if denom > EPSILON then 1.0 / denom else 0.0
	end
	local sinhKh = math.sinh(kh)
	local denom = 2.0 * sinhKh * sinhKh
	if denom <= 1.0e-12 then
		return 0.0
	end
	local argument = 2.0 * k * (finiteDepth - depth)
	if argument >= 700.0 then
		return 0.0
	end
	return math.cosh(argument) / denom
end

local function applyFiniteStokes(
	component: any,
	finiteDepth: number,
	depth: number,
	timeScale: number,
	accumulatorX: number,
	accumulatorZ: number
): (number, number)
	if type(component) ~= "table" then
		return accumulatorX, accumulatorZ
	end
	local amplitude = componentAmplitude(component)
	if amplitude <= EPSILON then
		return accumulatorX, accumulatorZ
	end
	local k = componentWavenumber(component)
	if k <= EPSILON or not isFiniteNumber(k) then
		return accumulatorX, accumulatorZ
	end
	local omega = componentOmega(component, k, finiteDepth)
	if omega <= 0.0 or not isFiniteNumber(omega) then
		return accumulatorX, accumulatorZ
	end
	local dx, dz = componentDirection(component)
	if dx == nil or dz == nil then
		return accumulatorX, accumulatorZ
	end
	local omegaEffective = omega * timeScale
	if omegaEffective <= 0.0 or not isFiniteNumber(omegaEffective) then
		return accumulatorX, accumulatorZ
	end

	local profile = finiteDepthProfile(k, finiteDepth, depth)
	if not isFiniteNumber(profile) or profile <= 0.0 then
		return accumulatorX, accumulatorZ
	end
	local speed = amplitude * amplitude * omegaEffective * k * profile
	if not isFiniteNumber(speed) or speed <= 0.0 then
		return accumulatorX, accumulatorZ
	end
	local nextX = accumulatorX + dx * speed
	local nextZ = accumulatorZ + dz * speed
	if not isFiniteNumber(nextX) or not isFiniteNumber(nextZ) then
		return accumulatorX, accumulatorZ
	end
	return nextX, nextZ
end

local function isSingleComponent(components: any): boolean
	return components.amplitude ~= nil
		or components.Amplitude ~= nil
		or components.BaseAmplitude ~= nil
		or components.baseAmplitude ~= nil
end

local function prepareDepth(depthBelowSurface: any): number
	local depth = finiteNumber(depthBelowSurface, 0.0)
	if depth < 0.0 then
		depth = 0.0
	end
	return depth
end

local function prepareMaxSpeed(maxSpeed: any, default: number): number
	local value = firstFinite(maxSpeed, default)
	if value == nil or value < 0.0 then
		return 0.0
	end
	return value
end

local function prepareTimeScale(timeScale: any): number
	local value = finiteNumber(timeScale, 1.0)
	if value < 0.0 then
		return 0.0
	end
	return value
end

local function verticalStokes(
	components: any,
	depthBelowSurface: any,
	maxSpeed: any,
	timeScale: any,
	finiteDepth: number?
): Vector3
	local depth = prepareDepth(depthBelowSurface)
	if finiteDepth ~= nil and finiteDepth > 0.0 then
		depth = math.min(depth, finiteDepth)
	end
	local cap = prepareMaxSpeed(maxSpeed, DEFAULT_MAX_STOKES_SPEED)
	local scale = prepareTimeScale(timeScale)
	if cap <= 0.0 or scale <= 0.0 or type(components) ~= "table" then
		return Vector3.new(0, 0, 0)
	end

	local sumX = 0.0
	local sumZ = 0.0

	if finiteDepth == nil or finiteDepth <= 0.0 or finiteDepth == math.huge then
		local count = #components
		if count > 0 then
			for index = 1, count do
				sumX, sumZ = applyDeepStokes(components[index], depth, scale, sumX, sumZ)
			end
		elseif isSingleComponent(components) then
			sumX, sumZ = applyDeepStokes(components, depth, scale, sumX, sumZ)
		end
	else
		local count = #components
		if count > 0 then
			for index = 1, count do
				sumX, sumZ = applyFiniteStokes(components[index], finiteDepth, depth, scale, sumX, sumZ)
			end
		elseif isSingleComponent(components) then
			sumX, sumZ = applyFiniteStokes(components, finiteDepth, depth, scale, sumX, sumZ)
		end
	end

	local x, z = clampHorizontalSpeed(sumX, sumZ, cap)
	if not isFiniteNumber(x) or not isFiniteNumber(z) then
		return Vector3.new(0, 0, 0)
	end
	return Vector3.new(x, 0, z)
end

-- Deep-water second-order Stokes drift vector at a depth below the surface.
function OceanWaveTransport.deepWaterStokesDrift(
	components: any,
	depthBelowSurface: number?,
	maxSpeed: number?,
	timeScale: number?
): Vector3
	return verticalStokes(components, depthBelowSurface, maxSpeed, timeScale, nil)
end

-- Finite-depth Stokes drift with the same vector convention. For kh >= 20 the
-- exact finite-depth profile is replaced by the deep-water exponential; for
-- kh <= 1e-6 the shallow-water limit is used. Depth below surface is clamped
-- into [0, waterDepth]. Non-positive/infinite waterDepth falls back to deep
-- water. The bottom value stays finite and non-negative.
function OceanWaveTransport.finiteDepthStokesDrift(
	components: any,
	waterDepth: number?,
	depthBelowSurface: number?,
	maxSpeed: number?,
	timeScale: number?
): Vector3
	local depth = finiteNumber(waterDepth, 0.0)
	if depth <= 0.0 or depth == math.huge or not isFiniteNumber(depth) then
		return verticalStokes(components, depthBelowSurface, maxSpeed, timeScale, nil)
	end
	return verticalStokes(components, depthBelowSurface, maxSpeed, timeScale, depth)
end

-- Smooth background current in studs/s. Deterministic function of (x, z, t).
-- Options (all optional):
--   prevailing / prevailingDrift = Vector3|Vector2  direct background drift
--   current = Vector3|Vector2                       alias for direct drift
--   currentX / currentZ                             direct drift components
--   direction (Vector3|Vector2|angle), speed        prevailing drift when no
--                                                   vector is supplied
--   prevailingSpeed                                 alias for speed (default 1.1)
--   tidalAmplitude                                  sinusoidal amplitude (0.35)
--   tidalPeriod / tidalPeriod2                      periods in seconds (18, 11.5)
--   tidalWavelength / tidalWavelength2              spatial periods (180, 110)
--   tidalPhase / tidalPhase2                        phase offsets (0.7, 2.1)
--   depthScale                                      e-folding depth (24 studs)
--   maxSpeed                                        vector magnitude cap (4)
--   timeScale                                       time multiplier (1)
function OceanWaveTransport.backgroundCurrent(
	x: number?,
	z: number?,
	t: number?,
	depth: number?,
	opts: any?
): Vector3
	if type(depth) == "table" and opts == nil then
		opts = depth
		depth = nil
	end
	if type(opts) ~= "table" then
		opts = nil
	end

	local px = finiteNumber(x, 0.0)
	local pz = finiteNumber(z, 0.0)
	local time = finiteNumber(t, 0.0)
	local depthValue = math.max(finiteNumber(depth, 0.0), 0.0)
	local timeScale = finiteNumber(opts and opts.timeScale, 1.0)
	if timeScale < 0.0 then
		timeScale = 0.0
	end
	time *= timeScale

	local maxSpeedValue = firstFinite(
		opts and opts.maxSpeed,
		opts and opts.currentMaxSpeed,
		opts and opts.backgroundMaxSpeed,
		DEFAULT_BACKGROUND_MAX_SPEED
	)
	if maxSpeedValue == nil or maxSpeedValue < 0.0 then
		maxSpeedValue = 0.0
	end

	-- Determine the prevailing drift vector first.
	local baseX: number? = nil
	local baseZ: number? = nil
	if opts ~= nil then
		local direct = firstFinite(opts.currentX, opts.CurrentX)
		local directZ = firstFinite(opts.currentZ, opts.CurrentZ)
		if direct ~= nil or directZ ~= nil then
			baseX = direct or 0.0
			baseZ = directZ or 0.0
		end
		if baseX == nil then
			local value = opts.prevailing
			if value == nil then
				value = opts.prevailingDrift
			end
			if value == nil then
				value = opts.baseCurrent
			end
			if value == nil then
				value = opts.current
			end
			if isFiniteVector3(value) then
				baseX = value.X
				baseZ = value.Z
			elseif isFiniteVector2(value) then
				baseX = value.X
				baseZ = value.Y
			end
		end
	end

	local dirX, dirZ = nil, nil
	if opts ~= nil then
		local value = opts.direction
		if value == nil then
			value = opts.currentDirection
		end
		if value == nil then
			value = opts.prevailingDirection
		end
		if isFiniteVector2(value) then
			local mag = math.sqrt(value.X * value.X + value.Y * value.Y)
			if mag > EPSILON then
				dirX = value.X / mag
				dirZ = value.Y / mag
			end
		elseif isFiniteVector3(value) then
			local mag = math.sqrt(value.X * value.X + value.Z * value.Z)
			if mag > EPSILON then
				dirX = value.X / mag
				dirZ = value.Z / mag
			end
		elseif isFiniteNumber(value) then
			dirX = math.cos(value)
			dirZ = math.sin(value)
		end
	end
	if dirX == nil or dirZ == nil then
		-- Default: mostly downwind, slightly across the swell (+X/+Z).
		local mag = math.sqrt(0.82 * 0.82 + 0.57 * 0.57)
		dirX = 0.82 / mag
		dirZ = 0.57 / mag
	end

	if baseX == nil or baseZ == nil then
		local speed = firstFinite(
			opts and opts.speed,
			opts and opts.prevailingSpeed,
			opts and opts.currentSpeed,
			1.1
		)
		if speed == nil or speed < 0.0 then
			speed = 0.0
		end
		baseX = dirX * speed
		baseZ = dirZ * speed
	end

	local tidalAmplitude = firstFinite(
		opts and opts.tidalAmplitude,
		opts and opts.currentAmplitude,
		0.35
	)
	if tidalAmplitude == nil then
		tidalAmplitude = 0.0
	end
	tidalAmplitude = math.abs(tidalAmplitude)

	local period1 = firstFinite(opts and opts.tidalPeriod, opts and opts.currentPeriod, 18.0)
	local period2 = firstFinite(opts and opts.tidalPeriod2, 11.5)
	if period1 == nil or period1 <= 0.0 then
		period1 = 18.0
	end
	if period2 == nil or period2 <= 0.0 then
		period2 = 11.5
	end
	local wavelength1 = firstFinite(opts and opts.tidalWavelength, 180.0)
	local wavelength2 = firstFinite(opts and opts.tidalWavelength2, 110.0)
	if wavelength1 == nil or wavelength1 <= 0.0 then
		wavelength1 = 180.0
	end
	if wavelength2 == nil or wavelength2 <= 0.0 then
		wavelength2 = 110.0
	end
	local phase1 = finiteNumber(opts and opts.tidalPhase, 0.7)
	local phase2 = finiteNumber(opts and opts.tidalPhase2, 2.1)

	local omega1 = TWO_PI / period1
	local omega2 = TWO_PI / period2
	local k1 = TWO_PI / wavelength1
	local k2 = TWO_PI / wavelength2

	local along = k1 * (px * dirX + pz * dirZ) - omega1 * time + phase1
	local crossPhase = k2 * (-px * dirZ + pz * dirX) - omega2 * time + phase2
	local tidalAlong = tidalAmplitude * math.sin(along)
	local tidalCross = tidalAmplitude * 0.55 * math.cos(crossPhase)

	local vx = baseX + dirX * tidalAlong - dirZ * tidalCross
	local vz = baseZ + dirZ * tidalAlong + dirX * tidalCross

	-- Depth attenuation: full at the surface, decaying smoothly below it.
	local depthScale = firstFinite(
		opts and opts.depthScale,
		opts and opts.depthFalloff,
		DEFAULT_DEPTH_SCALE
	)
	if depthScale == nil or depthScale <= 0.0 then
		if depthValue > 0.0 then
			vx = 0.0
			vz = 0.0
		end
	elseif depthValue > 0.0 then
		local ratio = depthValue / depthScale
		local attenuation = if ratio >= 700.0 then 0.0 else math.exp(-ratio)
		vx *= attenuation
		vz *= attenuation
	end

	vx, vz = clampHorizontalSpeed(vx, vz, maxSpeedValue)
	if not isFiniteNumber(vx) or not isFiniteNumber(vz) then
		return Vector3.new(0, 0, 0)
	end
	return Vector3.new(vx, 0.0, vz)
end

local function windageVector(opts: any): (number, number)
	if type(opts) ~= "table" then
		return 0.0, 0.0
	end
	local maxWindageValue = firstFinite(
		opts.maxWindageSpeed,
		opts.windageMaxSpeed,
		opts.maxWindage,
		DEFAULT_WINDAGE_MAX_SPEED
	)
	if maxWindageValue == nil or maxWindageValue < 0.0 then
		maxWindageValue = 0.0
	end

	local wx, wz = 0.0, 0.0
	local direct = opts.windageVelocity
	if direct == nil then
		direct = opts.windage
	end
	if isFiniteVector3(direct) then
		wx, wz = direct.X, direct.Z
	elseif isFiniteVector2(direct) then
		wx, wz = direct.X, direct.Y
	else
		local factor = firstFinite(
			opts.windageFactor,
			if type(opts.windage) == "number" then opts.windage else nil,
			0.02
		)
		if factor == nil or factor < 0.0 then
			factor = 0.0
		end

		local wind = opts.windVelocity
		if wind == nil then
			wind = opts.wind
		end
		if isFiniteVector3(wind) then
			wx, wz = wind.X * factor, wind.Z * factor
		elseif isFiniteVector2(wind) then
			wx, wz = wind.X * factor, wind.Y * factor
		else
			local dirX, dirZ = nil, nil
			local windDir = opts.windDirection
			if isFiniteVector2(windDir) then
				local magnitude = math.sqrt(windDir.X * windDir.X + windDir.Y * windDir.Y)
				if magnitude > EPSILON then
					dirX, dirZ = windDir.X / magnitude, windDir.Y / magnitude
				end
			elseif isFiniteVector3(windDir) then
				local magnitude = math.sqrt(windDir.X * windDir.X + windDir.Z * windDir.Z)
				if magnitude > EPSILON then
					dirX, dirZ = windDir.X / magnitude, windDir.Z / magnitude
				end
			elseif isFiniteNumber(windDir) then
				dirX, dirZ = math.cos(windDir), math.sin(windDir)
			end
			if dirX ~= nil and dirZ ~= nil then
				local windSpeed = firstFinite(opts.windSpeed, 0.0) or 0.0
				if windSpeed < 0.0 then
					windSpeed = 0.0
				end
				wx, wz = dirX * windSpeed * factor, dirZ * windSpeed * factor
			end
		end
	end

	wx, wz = clampHorizontalSpeed(wx, wz, maxWindageValue)
	return wx, wz
end

-- Combine background current + deep-water Stokes drift + bounded windage.
-- `opts` may contain a `background` subtable for backgroundCurrent options,
-- plus:
--   maxStokesSpeed / stokesMaxSpeed   Stokes cap (12 default)
--   stokesTimeScale / timeScale       Stokes time scale
--   maxWindageSpeed                   windage cap (1.5 default)
--   windVelocity / wind               wind vector (studs/s)
--   windDirection, windSpeed          alternative wind specification
--   windageFactor                     fraction of wind carried (0.02 default)
--   windage / windageVelocity         direct windage velocity (Vector3/2) or
--                                     numeric windageFactor
--   maxTotalSpeed                     optional final magnitude cap
-- The result is always a finite horizontal Vector3.
function OceanWaveTransport.totalSurfaceDrift(
	x: number?,
	z: number?,
	t: number?,
	depth: number?,
	components: any,
	opts: any?
): Vector3
	if type(opts) ~= "table" then
		opts = nil
	end
	local depthValue = math.max(finiteNumber(depth, 0.0), 0.0)

	local backgroundOpts: any = opts
	if opts ~= nil then
		if type(opts.background) == "table" then
			backgroundOpts = opts.background
		elseif type(opts.current) == "table" then
			backgroundOpts = opts.current
		end
	end
	local background = OceanWaveTransport.backgroundCurrent(x, z, t, depthValue, backgroundOpts)

	local stokesCap = firstFinite(
		opts and opts.maxStokesSpeed,
		opts and opts.stokesMaxSpeed,
		opts and opts.stokesCap,
		DEFAULT_MAX_STOKES_SPEED
	)
	local stokesScale = firstFinite(
		opts and opts.stokesTimeScale,
		opts and opts.timeScale,
		1.0
	)
	local stokes = OceanWaveTransport.deepWaterStokesDrift(components, depthValue, stokesCap, stokesScale)

	local wx, wz = windageVector(opts)

	local vx = background.X + stokes.X + wx
	local vz = background.Z + stokes.Z + wz
	if opts ~= nil then
		local totalCap = firstFinite(opts.maxTotalSpeed, opts.totalMaxSpeed)
		if totalCap ~= nil then
			if totalCap < 0.0 then
				totalCap = 0.0
			end
			vx, vz = clampHorizontalSpeed(vx, vz, totalCap)
		end
	end
	if not isFiniteNumber(vx) or not isFiniteNumber(vz) then
		return Vector3.new(0, 0, 0)
	end
	return Vector3.new(vx, 0.0, vz)
end

return OceanWaveTransport
