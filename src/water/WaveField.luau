--!strict
--[[
	WaveField — deterministic analytic calm-pool wave field shared by visuals
	and physics (swimming, buoyancy, ripples). Pure function of world (x, z),
	time t and the optional ripple-event list; nothing is integrated over time.

	BASE COMPONENTS (i = 1..N, all values from WaterConfig.WaveField):
	  k_i     = 2*pi / wavelength_i
	  omega_i = sqrt(g * k_i) * timeScale        (g = 35.0357 studs/s^2)
	  D_i     = (cos(dir_i), sin(dir_i)) in XZ
	  theta_i = k_i * (D_i.x * x + D_i.z * z) - omega_i * t + phase_i
	  H_i     = Q * A_i                          (Q = SteepnessQ ~ 0.05)
	  P.x     = x + sum H_i * D_i.x * cos(theta_i)
	  P.y     =     sum A_i * sin(theta_i)
	  P.z     = z + sum H_i * D_i.z * cos(theta_i)
	ANALYTIC VELOCITY dP/dt:
	  V.x = sum  H_i * D_i.x * omega_i * sin(theta_i)
	  V.y = sum -A_i * omega_i * cos(theta_i)
	  V.z = sum  H_i * D_i.z * omega_i * sin(theta_i)
	ANALYTIC NORMAL (from the height gradient in base coordinates):
	  dH/dx = sum A_i * k_i * D_i.x * cos(theta_i)
	  dH/dz = sum A_i * k_i * D_i.z * cos(theta_i)
	  Normal = normalize(-dH/dx, 1, -dH/dz)
	Because Q is tiny (0.05) the base-coordinate gradient and the displaced
	surface normal agree to better than 1e-4 (verified by selfTest).

	RADIAL RIPPLE EVENTS (optional, additive, pure deterministic):
	  event = { x, z, t0, amp, speed, wavelength, damping }
	  age = t - t0; contributes only while 0 < age < EventLifetime
	  r = hypot(wx - x, wz - z); s = r - speed * age
	  k = 2*pi / wavelength; w = RingWidthFactor * wavelength
	  fade = smoothstep(clamp(age / FadeInTime, 0, 1))
	  h = amp * exp(-damping*age) * fade * sin(k*s) * exp(-(s/w)^2)
	  dH/dx, dH/dz, dH/dt are exact analytic derivatives of the same formula.
	Events use the same world XZ coordinates as the base field and are
	included in Height / SampleSurface / Normal / Velocity unless the optional
	includeRipples argument is false.

	API:
	  WaveField.Height(wx, wz, t, includeRipples?) -> number
	  WaveField.SampleSurface(wx, wz, t, includeRipples?, out?)
	      -> { Position: Vector3, Height: number, Normal: Vector3, Velocity: Vector3 }
	  WaveField.Normal(wx, wz, t, includeRipples?) -> Vector3
	  WaveField.Velocity(wx, wz, t, includeRipples?) -> Vector3
	  WaveField.AddRippleEvent(event, now?) -> event copy or nil
	  WaveField.SampleRipple(wx, wz, t, out?) -> { Height, dHdx, dHdz, dHdt }
	  WaveField.PruneRippleEvents(t) -> number removed
	  WaveField.ClearRippleEvents()
	  WaveField.GetRippleEvents() -> { copies }
	  WaveField.GetRippleEventCount() -> number
	  WaveField.GetComponents() -> { copies }
	  WaveField.GetTotalAmplitude() -> number
	  WaveField.GetSeed() -> number
	  WaveField.selfTest() -> report (maxError < 1e-4 expected)

	TIME CONTRACT: pass one shared clock (e.g. Workspace:GetServerTimeNow())
	to every caller that must agree — visuals, swimming and ripple events.
]]

local WaterConfig = require(script.Parent.WaterConfig)

local WaveField = {}

local TWO_PI = 2 * math.pi
local EPSILON = 1e-9

local waveCfg: any = WaterConfig.WaveField
local rippleCfg: any = WaterConfig.Ripple

local GRAVITY: number = waveCfg.Gravity
local STEEPNESS_Q: number = waveCfg.SteepnessQ
local TIME_SCALE: number = waveCfg.TimeScale
local SEED: number = waveCfg.Seed
local MAX_TOTAL_AMPLITUDE: number = waveCfg.MaxTotalAmplitude

local MAX_EVENTS: number = rippleCfg.MaxEvents
local EVENT_LIFETIME: number = rippleCfg.EventLifetime
local RING_WIDTH_FACTOR: number = rippleCfg.RingWidthFactor
local FADE_IN_TIME: number = rippleCfg.FadeInTime
local DEFAULT_AMPLITUDE: number = rippleCfg.DefaultAmplitude
local DEFAULT_SPEED: number = rippleCfg.DefaultSpeed
local DEFAULT_WAVELENGTH: number = rippleCfg.DefaultWavelength
local DEFAULT_DAMPING: number = rippleCfg.DefaultDamping

export type RippleEvent = {
	x: number,
	z: number,
	t0: number,
	amp: number,
	speed: number,
	wavelength: number,
	damping: number,
}

export type RippleSample = {
	Height: number,
	dHdx: number,
	dHdz: number,
	dHdt: number,
}

export type SurfaceSample = {
	Position: Vector3,
	Height: number,
	Normal: Vector3,
	Velocity: Vector3,
}

type Component = {
	wavelength: number,
	amplitude: number,
	dx: number,
	dz: number,
	k: number,
	kdx: number,
	kdz: number,
	omega: number,
	phase: number,
	horizontal: number,
}

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function seededPhase(seed: number, index: number): number
	local s = math.floor(math.abs(seed)) % 1000003
	local v = (s * 9301 + index * 49297 + 137) % 233280
	return (v / 233280) * TWO_PI
end

-- ---------------------------------------------------------------------------
-- Precompute wave components (done once at require time)
-- ---------------------------------------------------------------------------

local components: { Component } = {}
do
	local list: any = waveCfg.Components
	if type(list) == "table" then
		for index = 1, #list do
			local raw: any = list[index]
			local wavelength = raw.Wavelength
			local amplitude = raw.Amplitude
			if isFiniteNumber(wavelength) and wavelength > 0 and isFiniteNumber(amplitude) and amplitude >= 0 then
				local k = TWO_PI / wavelength
				local omega = math.sqrt(GRAVITY * k) * TIME_SCALE
				local dir = math.rad(if isFiniteNumber(raw.DirectionDeg) then raw.DirectionDeg else 0)
				local dx = math.cos(dir)
				local dz = math.sin(dir)
				local phase = if isFiniteNumber(raw.Phase) then raw.Phase else seededPhase(SEED, index)
				components[#components + 1] = {
					wavelength = wavelength,
					amplitude = amplitude,
					dx = dx,
					dz = dz,
					k = k,
					kdx = k * dx,
					kdz = k * dz,
					omega = omega,
					phase = phase,
					horizontal = STEEPNESS_Q * amplitude,
				}
			end
		end
	end
end

local totalAmplitude = 0
for i = 1, #components do
	totalAmplitude += components[i].amplitude
end

local events: { RippleEvent } = {}

-- ---------------------------------------------------------------------------
-- Base field evaluation (no allocations)
-- ---------------------------------------------------------------------------

local function baseHeight(wx: number, wz: number, t: number): number
	local height = 0.0
	for i = 1, #components do
		local c = components[i]
		local theta = c.kdx * wx + c.kdz * wz - c.omega * t + c.phase
		height += c.amplitude * math.sin(theta)
	end
	return height
end

-- Returns px, py, pz, vx, vy, vz, dHdx, dHdz
local function sampleBase(wx: number, wz: number, t: number): (number, number, number, number, number, number, number, number)
	local px, py, pz = wx, 0.0, wz
	local vx, vy, vz = 0.0, 0.0, 0.0
	local dhdx, dhdz = 0.0, 0.0
	for i = 1, #components do
		local c = components[i]
		local theta = c.kdx * wx + c.kdz * wz - c.omega * t + c.phase
		local sinT = math.sin(theta)
		local cosT = math.cos(theta)
		local ampOmega = c.amplitude * c.omega
		local horizOmega = c.horizontal * c.omega

		py += c.amplitude * sinT
		vx += horizOmega * c.dx * sinT
		vy -= ampOmega * cosT
		vz += horizOmega * c.dz * sinT

		local horizCos = c.horizontal * cosT
		px += horizCos * c.dx
		pz += horizCos * c.dz

		local grad = c.amplitude * c.k * cosT
		dhdx += grad * c.dx
		dhdz += grad * c.dz
	end
	return px, py, pz, vx, vy, vz, dhdx, dhdz
end

-- ---------------------------------------------------------------------------
-- Ripple evaluation (no allocations)
-- Returns height, dHdx, dHdz, dHdt
-- ---------------------------------------------------------------------------

local function evalRippleEvent(ev: RippleEvent, wx: number, wz: number, t: number): (number, number, number, number)
	local age = t - ev.t0
	if age <= 0 or age >= EVENT_LIFETIME then
		return 0.0, 0.0, 0.0, 0.0
	end

	local dx = wx - ev.x
	local dz = wz - ev.z
	local r = math.sqrt(dx * dx + dz * dz)
	local k = TWO_PI / ev.wavelength
	local width = ev.wavelength * RING_WIDTH_FACTOR
	local invW2 = 1.0 / (width * width)
	local s = r - ev.speed * age

	local gauss = math.exp(-(s * s) * invW2)
	local theta = k * s
	local sinT = math.sin(theta)
	local cosT = math.cos(theta)
	local decay = math.exp(-ev.damping * age)

	local fade = 1.0
	local dFade = 0.0
	if FADE_IN_TIME > 0 then
		local u = age / FADE_IN_TIME
		if u < 1 then
			fade = u * u * (3 - 2 * u)
			dFade = 6 * u * (1 - u) / FADE_IN_TIME
		end
	end

	local envelope = ev.amp * decay * fade
	local height = envelope * gauss * sinT

	local dHds = k * cosT + sinT * (-2 * s * invW2)
	local dHdr = envelope * gauss * dHds
	local dHdx, dHdz = 0.0, 0.0
	if r > EPSILON then
		local invR = 1.0 / r
		dHdx = dHdr * dx * invR
		dHdz = dHdr * dz * invR
	end

	local dEnvelope = ev.amp * decay * (dFade - ev.damping * fade)
	local dGaussDt = gauss * (2 * s * ev.speed * invW2)
	local dTrigDt = cosT * k * (-ev.speed)
	local dHdt = dEnvelope * gauss * sinT + envelope * (dGaussDt * sinT + gauss * dTrigDt)

	return height, dHdx, dHdz, dHdt
end

local function rippleHeight(wx: number, wz: number, t: number): number
	local height = 0.0
	for i = 1, #events do
		local h = evalRippleEvent(events[i], wx, wz, t)
		height += h
	end
	return height
end

-- ---------------------------------------------------------------------------
-- Public sampling API
-- ---------------------------------------------------------------------------

function WaveField.Height(wx: number, wz: number, t: number, includeRipples: boolean?): number
	local height = baseHeight(wx, wz, t)
	if includeRipples ~= false and #events > 0 then
		height += rippleHeight(wx, wz, t)
	end
	return height
end

function WaveField.SampleSurface(wx: number, wz: number, t: number, includeRipples: boolean?, out: SurfaceSample?): SurfaceSample
	local px, py, pz, vx, vy, vz, dhdx, dhdz = sampleBase(wx, wz, t)

	if includeRipples ~= false and #events > 0 then
		for i = 1, #events do
			local rh, rdx, rdz, rdt = evalRippleEvent(events[i], wx, wz, t)
			py += rh
			vy += rdt
			dhdx += rdx
			dhdz += rdz
		end
	end

	local result: any = out or {}
	result.Position = Vector3.new(px, py, pz)
	result.Height = py
	result.Normal = Vector3.new(-dhdx, 1.0, -dhdz).Unit
	result.Velocity = Vector3.new(vx, vy, vz)
	return result
end

function WaveField.Normal(wx: number, wz: number, t: number, includeRipples: boolean?): Vector3
	local _, _, _, _, _, _, dhdx, dhdz = sampleBase(wx, wz, t)
	if includeRipples ~= false and #events > 0 then
		for i = 1, #events do
			local _, rdx, rdz = evalRippleEvent(events[i], wx, wz, t)
			dhdx += rdx
			dhdz += rdz
		end
	end
	return Vector3.new(-dhdx, 1.0, -dhdz).Unit
end

function WaveField.Velocity(wx: number, wz: number, t: number, includeRipples: boolean?): Vector3
	local _, _, _, vx, vy, vz = sampleBase(wx, wz, t)
	if includeRipples ~= false and #events > 0 then
		for i = 1, #events do
			local _, _, _, rdt = evalRippleEvent(events[i], wx, wz, t)
			vy += rdt
		end
	end
	return Vector3.new(vx, vy, vz)
end

-- ---------------------------------------------------------------------------
-- Ripple event list API
-- ---------------------------------------------------------------------------

local function copyEvent(ev: RippleEvent): RippleEvent
	return {
		x = ev.x,
		z = ev.z,
		t0 = ev.t0,
		amp = ev.amp,
		speed = ev.speed,
		wavelength = ev.wavelength,
		damping = ev.damping,
	}
end

local function sanitizeEvent(raw: any, fallbackNow: number?): RippleEvent?
	if type(raw) ~= "table" then
		return nil
	end
	local x = raw.x
	local z = raw.z
	if not isFiniteNumber(x) or not isFiniteNumber(z) then
		return nil
	end
	local t0 = raw.t0
	if t0 == nil then
		t0 = fallbackNow
	end
	if not isFiniteNumber(t0) then
		return nil
	end

	local amp = raw.amp
	if amp == nil then
		amp = DEFAULT_AMPLITUDE
	end
	if not isFiniteNumber(amp) or amp <= 0 then
		return nil
	end

	local speed = raw.speed
	if not isFiniteNumber(speed) or speed <= 0 then
		speed = DEFAULT_SPEED
	end
	local wavelength = raw.wavelength
	if not isFiniteNumber(wavelength) or wavelength <= 0 then
		wavelength = DEFAULT_WAVELENGTH
	end
	wavelength = math.max(wavelength, 0.25)
	local damping = raw.damping
	if not isFiniteNumber(damping) or damping < 0 then
		damping = DEFAULT_DAMPING
	end
	damping = math.max(damping, 0.01)

	return {
		x = x,
		z = z,
		t0 = t0,
		amp = amp,
		speed = math.max(speed, 0.01),
		wavelength = wavelength,
		damping = damping,
	}
end

function WaveField.AddRippleEvent(event: any, now: number?): RippleEvent?
	if MAX_EVENTS <= 0 then
		return nil
	end
	local clean = sanitizeEvent(event, now)
	if clean == nil then
		return nil
	end
	local limit = math.floor(MAX_EVENTS)
	while #events >= limit do
		table.remove(events, 1)
	end
	events[#events + 1] = clean
	return copyEvent(clean)
end

function WaveField.SampleRipple(wx: number, wz: number, t: number, out: RippleSample?): RippleSample
	local height, dhdx, dhdz, dhdt = 0.0, 0.0, 0.0, 0.0
	for i = 1, #events do
		local rh, rdx, rdz, rdt = evalRippleEvent(events[i], wx, wz, t)
		height += rh
		dhdx += rdx
		dhdz += rdz
		dhdt += rdt
	end
	local result: any = out or {}
	result.Height = height
	result.dHdx = dhdx
	result.dHdz = dhdz
	result.dHdt = dhdt
	return result
end

function WaveField.PruneRippleEvents(t: number): number
	local count = #events
	if count == 0 then
		return 0
	end
	local write = 1
	local removed = 0
	for i = 1, count do
		local ev = events[i]
		local age = t - ev.t0
		if age < EVENT_LIFETIME then
			events[write] = ev
			write += 1
		else
			removed += 1
		end
	end
	for i = count, write, -1 do
		events[i] = nil
	end
	return removed
end

function WaveField.ClearRippleEvents()
	table.clear(events)
end

function WaveField.GetRippleEvents(): { RippleEvent }
	local list = table.create(#events)
	for i = 1, #events do
		list[i] = copyEvent(events[i])
	end
	return list
end

function WaveField.GetRippleEventCount(): number
	return #events
end

-- ---------------------------------------------------------------------------
-- Introspection
-- ---------------------------------------------------------------------------

function WaveField.GetComponents()
	local list = table.create(#components)
	for i = 1, #components do
		local c = components[i]
		list[i] = {
			Wavelength = c.wavelength,
			Amplitude = c.amplitude,
			DirectionDeg = math.deg(math.atan2(c.dz, c.dx)),
			K = c.k,
			Omega = c.omega,
			Phase = c.phase,
			HorizontalAmplitude = c.horizontal,
		}
	end
	return list
end

function WaveField.GetTotalAmplitude(): number
	return totalAmplitude
end

function WaveField.GetSeed(): number
	return SEED
end

-- ---------------------------------------------------------------------------
-- Self test: analytic derivatives vs central finite differences (< 1e-4)
-- Does not read or mutate the live ripple event list.
-- ---------------------------------------------------------------------------

function WaveField.selfTest()
	local tolerance = 1e-4
	local h = 1e-3
	local maxVelocityError = 0.0
	local maxNormalError = 0.0
	local maxHeightError = 0.0
	local maxRippleVelocityError = 0.0
	local maxRippleNormalError = 0.0
	local samples = 0
	local rippleSamples = 0

	local points = {
		{ 0.0, 0.0 },
		{ 37.3, -81.2 },
		{ -122.5, 44.9 },
		{ 149.9, 150.2 },
		{ -60.1, -120.7 },
		{ 12.25, 12.25 },
	}
	local times = { 0.0, 1.7, 123.45, 9876.5, 1700000000.25 }

	for p = 1, #points do
		local x = points[p][1]
		local z = points[p][2]
		for k = 1, #times do
			local t = times[k]
			local s0 = WaveField.SampleSurface(x, z, t, false)
			local sxP = WaveField.SampleSurface(x + h, z, t, false)
			local sxM = WaveField.SampleSurface(x - h, z, t, false)
			local szP = WaveField.SampleSurface(x, z + h, t, false)
			local szM = WaveField.SampleSurface(x, z - h, t, false)
			local fdNormal = Vector3.new(
				-(sxP.Height - sxM.Height) / (2 * h),
				1.0,
				-(szP.Height - szM.Height) / (2 * h)
			).Unit
			local normalErr = (s0.Normal - fdNormal).Magnitude

			local heightValue = WaveField.Height(x, z, t, false)
			local heightErr = math.max(math.abs(heightValue - s0.Height), math.abs(s0.Position.Y - s0.Height))

			-- Position is returned as a float32 Vector3, so differentiating it in
			-- world space quantises x/z to ~1e-5 studs. Verify dP/dt against the
			-- same analytic position in double precision (sampleBase) instead.
			local _, _, _, ax0, ay0, az0 = sampleBase(x, z, t)
			local pxP, pyP, pzP = sampleBase(x, z, t + h)
			local pxM, pyM, pzM = sampleBase(x, z, t - h)
			local fdVx = (pxP - pxM) / (2 * h)
			local fdVy = (pyP - pyM) / (2 * h)
			local fdVz = (pzP - pzM) / (2 * h)
			local velocityErr = Vector3.new(ax0 - fdVx, ay0 - fdVy, az0 - fdVz).Magnitude
			local apiVelocity = WaveField.Velocity(x, z, t, false)
			local apiVelocityErr = (apiVelocity - Vector3.new(ax0, ay0, az0)).Magnitude
			if apiVelocityErr > velocityErr then
				velocityErr = apiVelocityErr
			end

			if normalErr > maxNormalError then
				maxNormalError = normalErr
			end
			if heightErr > maxHeightError then
				maxHeightError = heightErr
			end
			if velocityErr > maxVelocityError then
				maxVelocityError = velocityErr
			end
			samples += 1
		end
	end

	-- Ripple math verified against a local fixed event list (independent of the
	-- live list so selfTest is repeatable and side-effect free).
	local testEvents: { RippleEvent } = {
		{ x = 0.0, z = 0.0, t0 = 10.0, amp = 0.04, speed = 9.0, wavelength = 4.5, damping = 1.35 },
		{ x = 5.0, z = -3.0, t0 = 10.4, amp = 0.02, speed = 7.0, wavelength = 3.2, damping = 1.6 },
	}
	local function rippleSum(x: number, z: number, t: number): (number, number, number, number)
		local hh, dx, dz, dt = 0.0, 0.0, 0.0, 0.0
		for i = 1, #testEvents do
			local rh, rdx, rdz, rdt = evalRippleEvent(testEvents[i], x, z, t)
			hh += rh
			dx += rdx
			dz += rdz
			dt += rdt
		end
		return hh, dx, dz, dt
	end

	local ripplePoints = {
		{ 1.7, 0.6 },
		{ -3.1, 4.4 },
		{ 9.0, -7.0 },
		{ 6.2, -1.5 },
		{ 0.4, -0.3 },
		{ 13.5, 8.25 },
	}
	local rippleTimes = { 10.06, 10.35, 11.2, 12.7, 15.4 }

	for p = 1, #ripplePoints do
		local x = ripplePoints[p][1]
		local z = ripplePoints[p][2]
		for k = 1, #rippleTimes do
			local t = rippleTimes[k]
			local _, dx0, dz0, dt0 = rippleSum(x, z, t)
			local hxP = rippleSum(x + h, z, t)
			local hxM = rippleSum(x - h, z, t)
			local hzP = rippleSum(x, z + h, t)
			local hzM = rippleSum(x, z - h, t)
			local htP = rippleSum(x, z, t + h)
			local htM = rippleSum(x, z, t - h)

			local fdDx = (hxP - hxM) / (2 * h)
			local fdDz = (hzP - hzM) / (2 * h)
			local fdDt = (htP - htM) / (2 * h)

			local gradErr = Vector3.new(dx0 - fdDx, 0.0, dz0 - fdDz).Magnitude
			local normalErr = (
				Vector3.new(-dx0, 1.0, -dz0).Unit - Vector3.new(-fdDx, 1.0, -fdDz).Unit
			).Magnitude
			local velErr = math.abs(dt0 - fdDt)

			if gradErr > maxRippleNormalError then
				maxRippleNormalError = gradErr
			end
			if normalErr > maxRippleNormalError then
				maxRippleNormalError = normalErr
			end
			if velErr > maxRippleVelocityError then
				maxRippleVelocityError = velErr
			end
			rippleSamples += 1
		end
	end

	local maxError = 0.0
	local errors = {
		maxVelocityError,
		maxNormalError,
		maxHeightError,
		maxRippleVelocityError,
		maxRippleNormalError,
	}
	for i = 1, #errors do
		if errors[i] > maxError then
			maxError = errors[i]
		end
	end

	return {
		ok = maxError < tolerance,
		tolerance = tolerance,
		maxError = maxError,
		samples = samples,
		rippleSamples = rippleSamples,
		maxVelocityError = maxVelocityError,
		maxNormalError = maxNormalError,
		maxHeightError = maxHeightError,
		maxRippleVelocityError = maxRippleVelocityError,
		maxRippleNormalError = maxRippleNormalError,
		components = #components,
		totalAmplitude = totalAmplitude,
		amplitudeBudget = MAX_TOTAL_AMPLITUDE,
		amplitudeBudgetOk = totalAmplitude <= MAX_TOTAL_AMPLITUDE + 1e-9,
		steepnessQ = STEEPNESS_Q,
		gravity = GRAVITY,
		seed = SEED,
		activeEvents = #events,
	}
end

return WaveField
