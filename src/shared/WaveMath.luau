--!nonstrict
--[[
WaveMath - pure wave-mechanics helpers shared by the sampler, debug tools,
tests and diagnostics.

  * deep-water dispersion / period / phase-speed / group-speed helpers
  * finite-depth dispersion omega(k, h) and Newton wavenumber solve (precompute only)
  * FiniteDepthWavenumber(omega, depth, gravityStuds)  (5-8 Newton iterations)
  * NominalPeriod / EffectiveOmega / EffectivePeriod (waveSet timeScale aware)
  * GroupSpeedFiniteDepth(omega, k, depth) with stable shallow/deep limits
  * Analyze(waveSet) -> dominant period, per-layer component table, Hs, budget
  * SignificantHeightFromSeries(samples, dt) -> average height of top 1/3 waves
  * TargetVariance(hs), VarianceToAmplitudes(variances)
  * FoamFromCompression(compression, threshold, falloff)

Conventions match OceanWaves:
  theta = k * (D.x*x + D.z*z) - omega * t + phase
  omega = sqrt(g * k * tanh(k * h)) ; deep water tanh -> 1
All lengths are studs, time seconds, angles radians.
]]

local WaveMath = {}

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

assert(PhysicsUnits ~= nil, "WaveMath requires PhysicsUnits")

local TWO_PI = 2.0 * math.pi

local function gravityOr(value: number?): number
	if type(value) == "number" and value > 0 then
		return value
	end
	return PhysicsUnits.GravityStudsPerSecond2
end

local function clamp(v: number, lo: number, hi: number): number
	if v < lo then return lo elseif v > hi then return hi end
	return v
end

-- Positive finite number or 0 (guards NaN / zero / infinity / non-number).
local function finitePositive(value: any): number
	if type(value) ~= "number" or value ~= value or value <= 0.0 or value == math.huge then
		return 0.0
	end
	return value
end

-- Playback multiplier: only positive finite values are meaningful; anything
-- else (nil, NaN, zero, negative, infinity) falls back to 1.
local function normalizedTimeScale(timeScale: any): number
	if type(timeScale) == "number" and timeScale == timeScale and timeScale > 0.0 and timeScale ~= math.huge then
		return timeScale
	end
	return 1.0
end

function WaveMath.Wavenumber(wavelengthStuds: number): number
	return TWO_PI / math.max(wavelengthStuds, 1.0e-4)
end

function WaveMath.DeepWaterOmega(wavelengthStuds: number, gravityStuds: number?): number
	return PhysicsUnits.DeepWaterAngularFrequency(wavelengthStuds, gravityStuds)
end

function WaveMath.DeepWaterPeriod(wavelengthStuds: number, gravityStuds: number?): number
	return PhysicsUnits.DeepWaterPeriod(wavelengthStuds, gravityStuds)
end

function WaveMath.PhaseSpeed(wavelengthStuds: number, gravityStuds: number?): number
	return PhysicsUnits.PhaseSpeed(wavelengthStuds, gravityStuds)
end

function WaveMath.GroupSpeed(wavelengthStuds: number, gravityStuds: number?): number
	return PhysicsUnits.GroupSpeed(wavelengthStuds, gravityStuds)
end

function WaveMath.DeepGroupSpeedFromOmega(omega: number, k: number): number
	if k <= 1.0e-9 then
		return 0.0
	end
	return 0.5 * (omega / k)
end

-- omega = sqrt(g * k * tanh(k * depth)).  Deep water when depth is nil/<=0 or
-- k*depth >= 20 (tanh = 1 to double precision).
function WaveMath.FiniteDepthOmega(k: number, depth: number, gravityStuds: number?): number
	local g = gravityOr(gravityStuds)
	local kk = math.max(k, 1.0e-9)
	if type(depth) ~= "number" or depth <= 0 or kk * depth >= 20.0 then
		return math.sqrt(g * kk)
	end
	return math.sqrt(g * kk * math.tanh(kk * depth))
end

-- Period in seconds for an unscaled angular frequency: T = 2*pi/omega.
-- Non-finite / zero / negative omega -> 0.
function WaveMath.NominalPeriod(omega: number): number
	local w = finitePositive(omega)
	if w <= 0.0 then
		return 0.0
	end
	return TWO_PI / w
end

-- Angular frequency as seen by the sampler: omega * timeScale.
-- timeScale nil/invalid/non-positive falls back to 1; invalid omega -> 0.
function WaveMath.EffectiveOmega(omega: number, timeScale: number?): number
	local w = finitePositive(omega)
	if w <= 0.0 then
		return 0.0
	end
	return w * normalizedTimeScale(timeScale)
end

-- Period in raw-clock seconds: T_eff = 2*pi/(omega*timeScale) = T_nom/timeScale.
function WaveMath.EffectivePeriod(omega: number, timeScale: number?): number
	local wEff = WaveMath.EffectiveOmega(omega, timeScale)
	if wEff <= 0.0 then
		return 0.0
	end
	return TWO_PI / wEff
end

-- Deep-water group speed on the sampler clock: cg = 0.5*(omega/k)*timeScale.
-- Effective period and effective group speed use the same timeScale contract
-- so envelope travel and crest phase stay coherent in raw-clock seconds.
function WaveMath.EffectiveGroupSpeed(omega: number, k: number, timeScale: number?): number
	local w = finitePositive(omega)
	local kk = finitePositive(k)
	if w <= 0.0 or kk <= 0.0 then
		return 0.0
	end
	return 0.5 * (w / kk) * normalizedTimeScale(timeScale)
end

-- Finite-depth group speed: cg = 0.5 * cp * (1 + 2*k*h / sinh(2*k*h)),
-- cp = omega/k.  Limits: kh -> 0 gives cg -> cp (shallow water); kh -> inf
-- gives cg -> 0.5*cp (deep water).  For 2*k*h >= 20 the sinh term is < 1e-7
-- and treated as the deep limit so sinh never overflows.  depth nil/<=0 uses
-- the deep-water formula.
function WaveMath.GroupSpeedFiniteDepth(omega: number, k: number, depth: number, gravityStuds: number?): number
	local w = finitePositive(omega)
	local kk = finitePositive(k)
	if w <= 0.0 or kk <= 0.0 then
		return 0.0
	end
	local smallK = kk <= 1.0e-9
	if type(depth) ~= "number" or depth ~= depth or depth <= 0.0 or depth == math.huge then
		if smallK then
			return 0.0
		end
		return 0.5 * (w / kk)
	end
	local g = gravityOr(gravityStuds)
	-- In the shallow limit k -> 0, omega/k is 0/0-prone; use sqrt(g*h).
	local phase = if smallK then math.sqrt(g * depth) else w / kk
	local x = 2.0 * kk * depth
	local ratio = if x >= 20.0 then 0.0 else x / math.sinh(x)
	return phase * 0.5 * (1.0 + ratio)
end

-- Solve g * k * tanh(k * h) = omega^2 for k with Newton iterations.
-- Precompute-only: never call per frame / per vertex.  Returns the wavenumber in
-- radians/stud and the number of iterations used as a second return value.
function WaveMath.FiniteDepthWavenumber(omega: number, depth: number, gravityStuds: number?): (number, number)
	local g = gravityOr(gravityStuds)
	local w = math.max(omega, 1.0e-9)
	local w2 = w * w
	local kDeep = w2 / g
	if type(depth) ~= "number" or depth <= 0 or kDeep * depth >= 20.0 then
		return kDeep, 0
	end

	-- Shallow-water initial guess is k = omega / sqrt(g*h); taking the max with
	-- the deep-water guess keeps Newton well behaved on both sides of the band.
	local kShallow = w / math.sqrt(g * depth)
	local k = math.max(kDeep, kShallow)
	local iterations = 0
	for _ = 1, 8 do
		iterations += 1
		local kd = k * depth
		local th = math.tanh(kd)
		local sech2 = 1.0 - th * th
		local f = g * k * th - w2
		local df = g * (th + kd * sech2)
		if df <= 1.0e-12 then
			break
		end
		local nextK = k - f / df
		if nextK <= 1.0e-9 or nextK ~= nextK then
			nextK = k * 0.5
		end
		if math.abs(nextK - k) <= 1.0e-10 * math.max(k, 1.0) then
			k = nextK
			break
		end
		k = nextK
	end
	return k, iterations
end

-- Spectral variance m0 for a target significant wave height: Hs = 4*sqrt(m0)
-- => m0 = Hs^2 / 16.
function WaveMath.TargetVariance(hsStuds: number): number
	local hs = math.max(hsStuds, 0.0)
	return hs * hs / 16.0
end

function WaveMath.AmplitudeToVariance(amplitudeStuds: number): number
	return 0.5 * amplitudeStuds * amplitudeStuds
end

-- Convert component variance (m0_i) to component amplitude: A_i = sqrt(2*m0_i).
-- Accepts a single number or an array of variances.
function WaveMath.VarianceToAmplitudes(variances: any): any
	if type(variances) == "number" then
		return math.sqrt(math.max(2.0 * variances, 0.0))
	end
	local out = {}
	if type(variances) == "table" then
		for i = 1, #variances do
			out[i] = math.sqrt(math.max(2.0 * variances[i], 0.0))
		end
	end
	return out
end

-- Visual foam eligibility from horizontal compression = clamp(1 - Jacobian, 0, 1).
-- Mirrors OceanWaves.foamFromJacobian (same threshold/falloff semantics):
-- compression <= 1-threshold -> 0; rising smoothly to 1 at compression
-- >= 1-threshold+falloff.  Monotonic non-decreasing in compression.
function WaveMath.FoamFromCompression(compression: number, threshold: number?, falloff: number?): number
	local th = if type(threshold) == "number" then threshold else 0.64
	local fo = math.max(if type(falloff) == "number" then falloff else 0.28, 1.0e-4)
	local jacobian = 1.0 - clamp(compression, 0.0, 1.0)
	if jacobian >= th or th <= 0.0 then
		return 0.0
	end
	local t = clamp((th - jacobian) / fo, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
end

-- Significant wave height from a sampled elevation record: mean wave height
-- (crest minus preceding trough, split at upward zero crossings) of the
-- highest one third of waves.  Returns 0 when no full wave is present.
function WaveMath.SignificantHeightFromSeries(samples: { number }, dt: number?): number
	local count = #samples
	if count < 3 then
		return 0.0
	end
	local heights = {}
	local inWave = false
	local crest = -math.huge
	local trough = math.huge
	local prev = samples[1]
	if prev > 0 then
		-- Started above zero: wait for the first upward crossing (a full wave
		-- needs an up-crossing start so partial leading crests are not counted).
		inWave = false
	else
		inWave = true
		trough = prev
		crest = prev
	end
	for i = 2, count do
		local cur = samples[i]
		if cur ~= cur then
			continue
		end
		if not inWave then
			if prev <= 0 and cur > 0 then
				inWave = true
				trough = math.min(prev, 0.0)
				crest = cur
			end
		else
			if cur > crest then crest = cur end
			if cur < trough then trough = cur end
			if prev <= 0 and cur > 0 then
				local h = crest - trough
				if h > 0 then
					heights[#heights + 1] = h
				end
				inWave = true
				trough = 0.0
				crest = cur
			end
		end
		prev = cur
	end
	if #heights == 0 then
		return 0.0
	end
	table.sort(heights, function(a, b) return a > b end)
	local topCount = math.max(1, math.floor(#heights / 3))
	local sum = 0.0
	for i = 1, topCount do
		sum += heights[i]
	end
	return sum / topCount
end

-- Analyze a waveSet built by StormWaveSet / OceanWaves.
-- Dominant component = largest amplitude (ties broken by longer wavelength);
-- PeakPeriod uses Spectrum.PeakWavelength when present, else the dominant period.
function WaveMath.Analyze(waveSet: any)
	if waveSet == nil then
		return {
			DominantWavelength = 0,
			DominantPeriod = 0,
			PeakPeriod = 0,
			ComponentCount = 0,
			Hs = 0,
			TotalVariance = 0,
			Budget = 0,
			Components = {},
			Dominant = {
				Key = nil,
				Layer = nil,
				Class = nil,
				Wavelength = 0,
				Amplitude = 0,
				Omega = 0,
				K = 0,
				Period = 0,
				NominalPeriod = 0,
				EffectivePeriod = 0,
			},
		}
	end
	local waves = waveSet._waves
	if waves == nil then
		waves = {}
		local ok, list = pcall(function()
			local parent = script.Parent
			if parent == nil then
				return nil
			end
			local mod = require((parent:WaitForChild("OceanWaves", 2) :: any))
			return mod.listWaves(waveSet)
		end)
		if ok and type(list) == "table" then
			waves = list
		end
	end

	local components = {}
	local totalVariance = 0.0
	local budget = 0.0
	local dominantWavelength = 0.0
	local dominantAmplitude = -1.0
	local dominantOmega = 0.0
	local dominantK = 0.0
	local dominantKey = nil
	local dominantLayer = nil
	local dominantClass = nil
	local g = gravityOr(nil)
	local timeScaleRaw: any = nil
	if waveSet.config ~= nil then
		timeScaleRaw = waveSet.config.timeScale
	end
	local timeScale = tonumber(timeScaleRaw) or 1.0
	for i = 1, #waves do
		local w = waves[i]
		local wavelength = tonumber(w.wavelength) or 0.0
		local amplitude = tonumber(w.amplitude) or 0.0
		local k = tonumber(w.wavenumber) or WaveMath.Wavenumber(wavelength)
		local omega = tonumber(w.angularFrequency) or PhysicsUnits.DeepWaterAngularFrequency(wavelength, g)
		local steepness = tonumber(w.steepness) or 0.0
		local period = TWO_PI / math.max(omega, 1.0e-9)
		local nominalPeriod = WaveMath.NominalPeriod(omega)
		local effectivePeriod = WaveMath.EffectivePeriod(omega, timeScale)
		local groupSpeed = WaveMath.EffectiveGroupSpeed(omega, k, timeScale)
		local variance = 0.5 * amplitude * amplitude
		totalVariance += variance
		budget += steepness
		components[i] = {
			Key = w.Key,
			Layer = w.Layer,
			Class = w.Class or w.group,
			Wavelength = wavelength,
			Amplitude = amplitude,
			Omega = omega,
			K = k,
			Q = tonumber(w.Q) or 0.0,
			Period = period,
			NominalPeriod = nominalPeriod,
			EffectivePeriod = effectivePeriod,
			GroupSpeed = groupSpeed,
			DirectionX = tonumber(w.directionX) or 0.0,
			DirectionZ = tonumber(w.directionZ) or 0.0,
			Phase = tonumber(w.phase) or 0.0,
			Steepness = steepness,
			Variance = variance,
		}
		if amplitude > dominantAmplitude + 1.0e-12
			or (math.abs(amplitude - dominantAmplitude) <= 1.0e-12 and wavelength > dominantWavelength)
		then
			dominantAmplitude = amplitude
			dominantWavelength = wavelength
			dominantOmega = omega
			dominantK = k
			dominantKey = w.Key
			dominantLayer = w.Layer
			dominantClass = w.Class or w.group
		end
	end

	local dominantPeriod = if dominantWavelength > 0
		then PhysicsUnits.DeepWaterPeriod(dominantWavelength, g)
		else 0.0
	local dominantNominalPeriod = if dominantOmega > 0
		then WaveMath.NominalPeriod(dominantOmega)
		else dominantPeriod
	local dominantEffectivePeriod = if dominantOmega > 0
		then WaveMath.EffectivePeriod(dominantOmega, timeScale)
		else dominantPeriod
	local dominantGroupSpeed = if dominantOmega > 0 and dominantK > 0
		then WaveMath.EffectiveGroupSpeed(dominantOmega, dominantK, timeScale)
		else 0.0

	local peakWavelength = dominantWavelength
	local spectrum = waveSet.spectrumCfg
	if spectrum ~= nil and type(spectrum.PeakWavelength) == "number" and spectrum.PeakWavelength > 0 then
		peakWavelength = spectrum.PeakWavelength
	elseif waveSet.config ~= nil and type(waveSet.config.peakWavelength) == "number" and waveSet.config.peakWavelength > 0 then
		peakWavelength = waveSet.config.peakWavelength
	end
	local peakPeriod = if peakWavelength > 0
		then PhysicsUnits.DeepWaterPeriod(peakWavelength, g)
		else dominantPeriod

	local hs = waveSet.spectrumHs
	if type(hs) ~= "number" or hs ~= hs then
		hs = 4.0 * math.sqrt(math.max(totalVariance, 0.0))
	end
	if waveSet.steepnessSum ~= nil and (#waves > 0) then
		budget = waveSet.steepnessSum
	end

	return {
		DominantWavelength = dominantWavelength,
		DominantPeriod = dominantPeriod,
		PeakPeriod = peakPeriod,
		ComponentCount = #waves,
		Hs = hs,
		TotalVariance = totalVariance,
		Budget = budget,
		Components = components,
		Dominant = {
			Key = dominantKey,
			Layer = dominantLayer,
			Class = dominantClass,
			Wavelength = dominantWavelength,
			Amplitude = if dominantAmplitude > 0 then dominantAmplitude else 0.0,
			Omega = dominantOmega,
			K = dominantK,
			Period = dominantPeriod,
			NominalPeriod = dominantNominalPeriod,
			EffectivePeriod = dominantEffectivePeriod,
			GroupSpeed = dominantGroupSpeed,
		},
	}
end

return WaveMath
