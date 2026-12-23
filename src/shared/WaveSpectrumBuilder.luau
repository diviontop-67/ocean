--!nonstrict
--[[
WaveSpectrumBuilder - deterministic JONSWAP-shaped directional component
builder (authoring helper).  All lengths studs, time seconds, angles radians.

  local components = WaveSpectrumBuilder.BuildJONSWAP({
      GravityStuds = PhysicsUnits.GravityStudsPerSecond2,
      PeakPeriodSeconds = 6.7,
      HsStuds = 18,
      ComponentCount = 10,
      Gamma = 3.3,
      DirectionSpreadDegrees = 22,
      Direction = Vector2.new(1, 0),
      Seed = 1701,
      Choppiness = 0.55,
  })
  -- { Amplitude, Omega, K, Wavelength, DirectionX, DirectionZ, Phase, Q, Steepness }

Each component's Omega/K/Wavelength/Phase stay fixed for the life of a sea
state; weather transitions should only change Amplitude (and Q with it).
The deep-water relation K = omega^2 / g is used; use WaveMath.FiniteDepth*
for a shallow-zone partition.
]]

local WaveSpectrumBuilder = {}

local PhysicsUnits = nil
do
	local ok, mod = pcall(function()
		if script ~= nil and script.Parent ~= nil then
			return require(script.Parent:WaitForChild("PhysicsUnits", 2))
		end
		return require("./PhysicsUnits")
	end)
	if ok and type(mod) == "table" then
		PhysicsUnits = mod
	end
end
assert(PhysicsUnits ~= nil, "WaveSpectrumBuilder requires PhysicsUnits")

local TWO_PI = 2.0 * math.pi
local MODULUS = 4294967296.0

local function clamp(v: number, lo: number, hi: number): number
	if v < lo then return lo elseif v > hi then return hi end
	return v
end

local function safeNormalize(value: number, fallback: number): number
	if value <= 1.0e-12 or value ~= value then
		return fallback
	end
	return value
end

-- Shape only (not normalized); final amplitudes are calibrated to Hs below.
function WaveSpectrumBuilder.JonswapShape(omega: number, omegaPeak: number, gamma: number): number
	omega = math.max(omega, 1.0e-4)
	omegaPeak = math.max(omegaPeak, 1.0e-4)
	local sigma = if omega <= omegaPeak then 0.07 else 0.09
	local normalizedOffset = (omega - omegaPeak) / (sigma * omegaPeak)
	local peakEnhancement = math.exp(-0.5 * normalizedOffset * normalizedOffset)
	local ratio = omegaPeak / omega
	local base = (omega ^ -5) * math.exp(-1.25 * ratio ^ 4)
	return base * (gamma ^ peakEnhancement)
end

-- Small deterministic LCG usable in Studio and Lune (no Random service).
local function nextUnit(state: number): (number, number)
	local nextState = (state * 1664525.0 + 1013904223.0) % MODULUS
	if nextState < 0 then
		nextState += MODULUS
	end
	return nextState / MODULUS, nextState
end

local function resolveDirection(value: any): (number, number)
	if value == nil then
		return 1.0, 0.0
	end
	if type(value) == "table" then
		local x = tonumber(value.X or value.x or value[1]) or 0.0
		local y = tonumber(value.Y or value.y or value[2]) or 0.0
		local mag = math.sqrt(x * x + y * y)
		if mag > 1.0e-6 then
			return x / mag, y / mag
		end
		return 1.0, 0.0
	end
	return 1.0, 0.0
end

function WaveSpectrumBuilder.BuildJONSWAP(options: any)
	assert(type(options) == "table", "WaveSpectrumBuilder.BuildJONSWAP: options table required")
	local gravity = tonumber(options.GravityStuds) or PhysicsUnits.GravityStudsPerSecond2
	local peakPeriod = tonumber(options.PeakPeriodSeconds)
	local hsStuds = tonumber(options.HsStuds)
	assert(gravity > 0, "GravityStuds must be positive")
	assert(peakPeriod ~= nil and peakPeriod > 0, "PeakPeriodSeconds required")
	assert(hsStuds ~= nil and hsStuds > 0, "HsStuds required")

	local count = math.clamp(math.floor(tonumber(options.ComponentCount) or 8), 4, 16)
	local gamma = clamp(tonumber(options.Gamma) or 3.3, 1.0, 7.0)
	local spreadDegrees = clamp(tonumber(options.DirectionSpreadDegrees) or 18.0, 0.0, 60.0)
	local baseDirX, baseDirZ = resolveDirection(options.Direction)
	local omegaPeak = TWO_PI / math.max(peakPeriod, 1.0e-4)
	local omegaMin = omegaPeak * math.max(tonumber(options.MinOmegaRatio) or 0.55, 0.05)
	local omegaMax = omegaPeak * math.max(tonumber(options.MaxOmegaRatio) or 2.40, 0.1)
	if omegaMax <= omegaMin then
		omegaMax = omegaMin * 1.5
	end
	local deltaOmega = (omegaMax - omegaMin) / count
	local rngState = math.floor(tonumber(options.Seed) or 1701) % 2147483647
	if rngState <= 0 then rngState = 1701 end

	local raw = {}
	local rawVariance = 0.0
	for index = 1, count do
		local omega = omegaMin + (index - 0.5) * deltaOmega
		local energyShape = WaveSpectrumBuilder.JonswapShape(omega, omegaPeak, gamma) * deltaOmega
		local rawAmplitude = math.sqrt(math.max(2.0 * energyShape, 0.0))

		local r, s1 = nextUnit(rngState)
		rngState = s1
		local angle = math.rad((r * 2.0 - 1.0) * spreadDegrees)
		local cosAngle = math.cos(angle)
		local sinAngle = math.sin(angle)
		local dirX = baseDirX * cosAngle - baseDirZ * sinAngle
		local dirZ = baseDirX * sinAngle + baseDirZ * cosAngle
		local dirMag = math.sqrt(dirX * dirX + dirZ * dirZ)
		if dirMag > 1.0e-6 then
			dirX, dirZ = dirX / dirMag, dirZ / dirMag
		else
			dirX, dirZ = baseDirX, baseDirZ
		end

		-- Deep-water dispersion: K = omega^2 / g.
		local waveNumber = (omega * omega) / gravity
		local wavelength = TWO_PI / math.max(waveNumber, 1.0e-9)
		local rp, s2 = nextUnit(rngState)
		rngState = s2
		local phase = rp * TWO_PI

		raw[index] = {
			Amplitude = rawAmplitude,
			Omega = omega,
			K = waveNumber,
			Wavelength = wavelength,
			DirectionX = dirX,
			DirectionZ = dirZ,
			Phase = phase,
			Q = 0.0,
			Steepness = 0.0,
		}
		rawVariance += 0.5 * rawAmplitude * rawAmplitude
	end

	local targetVariance = (hsStuds * hsStuds) / 16.0
	local scale = math.sqrt(targetVariance / safeNormalize(rawVariance, 1.0e-12))

	local steepnessSum = 0.0
	for _, component in ipairs(raw) do
		component.Amplitude *= scale
		steepnessSum += component.K * component.Amplitude
	end

	-- Conservative shared Q so sum(Q*k*A) <= 0.80 (foldover ceiling).
	local requestedChoppiness = clamp(tonumber(options.Choppiness) or 0.55, 0.0, 1.0)
	local sharedQ = math.min(requestedChoppiness, 0.80 / math.max(steepnessSum, 1.0e-5))
	for _, component in ipairs(raw) do
		component.Q = sharedQ
		component.Steepness = sharedQ * component.K * component.Amplitude
	end

	return raw
end

return WaveSpectrumBuilder
