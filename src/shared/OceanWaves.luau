--!strict
--[[
OceanWaves - deterministic, server/client-consistent Gerstner ocean sampler for Roblox.

OVERVIEW
  The surface is a pure function of base (x, z), time t, wave-set configuration,
  and the (optional) local water depth.  Nothing is stored between samples, so
  the server and clients produce the same result when given the same seed and
  synchronized time.  No custom shaders, external assets, or imported materials
  are required: use the sampled displaced point, normal, tangent frame,
  Jacobian and foamSource to drive mesh/vertex output, particles, Neon/Beam
  crest lines, foam, or gameplay queries.

  The spectrum is JONSWAP-like: wave amplitudes come from the JONSWAP frequency
  shape (gamma = 3.3 default; gamma = 1 reproduces Pierson-Moskowitz) with
  representative preset peak wavelengths.  Directions are sampled from a
  cos^(2s)(delta/2) directional distribution around windDirection, with s
  decreasing toward short chop so long swell is tighter than high-frequency
  waves.  windSpeed (studs/s) widens/narrows directional spread relative to the
  preset's wind speed; overall wave energy is controlled by the preset and
  amplitudeScale/baseAmplitude rather than a U10 wave-height formula.
  Dispersions use g = 35.0357 studs/s^2 (9.81 m/s^2 at 0.28 m/stud):
      deep:    omega = sqrt(g * k)
      shallow: omega = sqrt(g * k * tanh(k * d))
  Wavelengths are 60-200 studs (long swell), 18-50 (mid), and 3.5-12 (short
  chop).  At least one component per group is guaranteed; N is clamped 6..10.
  Wavelengths are log-stratified with seeded jitter and are not harmonically
  related, so the default sea does not visibly repeat.

UNITS / CONVENTIONS
  * Lengths: studs.  Time: seconds.  Angles: radians.
  * Y is up.  windDirection = 0 blows toward +X; pi/2 blows toward +Z.
  * windSpeed is in studs/s (1 m/s ~= 3.571 studs/s).
  * A wave direction is D = (cos(angle), sin(angle)) in XZ.
  * Gerstner displacement at base point (x, z):
        theta_i = k_i * (D_i.x*x + D_i.z*z) - omega_i * t * timeScale + phase_i
        x' = x + sum H_i * D_i.x * cos(theta_i)
        y' =     sum A_i * sin(theta_i)
        z' = z + sum H_i * D_i.z * cos(theta_i)
    where H_i = Q_i * A_i = steepness_i / k_i.  The horizontal steepness budget
    sum(Q_i * k_i * A_i) is clamped to <= config.steepness <= maxSteepness <=
    0.98, and each wave is capped at perWaveSteepnessCap.  This also keeps the
    horizontal Jacobian J = (1+dx'/dx)(1+dz'/dz) - (dx'/dz)(dz'/dx) positive,
    so crests sharpen without looping.
  * Normal orientation: in Roblox's cross-product convention
    Vector3.new(1,0,0):Cross(Vector3.new(0,0,1)) = (0,-1,0), so the +Y normal is
    normalize(cross(dP/dz, dP/dx)); tangent = normalize(dP/dx) and
    bitangent = normalize(dP/dz).  Flat water yields normal (0, 1, 0).
  * sampleSurface(waveSet, x, z, t) treats (x, z) as LAGRANGIAN base coordinates.
  * getHeight / getNormal / getFlow / getSurfaceInfo(waveSet, x, z, t) treat
    (x, z) as WORLD/EULERIAN XZ: they numerically invert the horizontal
    displacement so the returned surface point is at the requested XZ.

API
  OceanWaves.new(config?)                         -> WaveSet
  OceanWaves.createWaveSet(presetName, opts?)     -> WaveSet
  OceanWaves.preset(presetName, opts?)            -> WaveSet  (alias)
  OceanWaves.getConfig(waveSet)                   -> OceanConfig (copy)
  OceanWaves.listWaves(waveSet)                   -> { WaveComponent } (copies)
  OceanWaves.clone(waveSet, overrides?)           -> WaveSet
  OceanWaves.setDepthAt(waveSet, depthFn?)        -> WaveSet (same table)
  OceanWaves.sampleSurface(waveSet, x, z, t, out?)-> SurfaceSample
  OceanWaves.sampleInto(out, waveSet, x, z, t)    -> SurfaceSample
  OceanWaves.newSampleTable()                     -> SurfaceSample
  OceanWaves.getHeight(waveSet, x, z, t, opts?)   -> number
  OceanWaves.getNormal(waveSet, x, z, t, opts?)   -> Vector3
  OceanWaves.getFlow(waveSet, x, z, t, opts?)     -> Vector3  (dP/dt, studs/s)
  OceanWaves.getSurfaceInfo(waveSet, x, z, t, opts?, out?) -> SurfaceSample
  OceanWaves.getSurfaceState(waveSet, x, z, t, opts?, out?) -> SurfaceSample
      (single inversion + fused evaluate producing y/normal/velocity/J/foam)
  OceanWaves.selfTest()                           -> SelfTestResult

  presets: "calm", "normal" (default), "stormy".
  config fields include: preset, seed, waveCount, windDirection, windSpeed,
  gamma, steepness, amplitudeScale, timeScale, seaDepth, baseAmplitude,
  peakWavelength, maxSteepness, perWaveSteepnessCap, foamThreshold,
  foamFalloff, shoalTransition, maxShoalGain, shoalSteepnessBoost,
  directionalSpreadPeak, depthFunction, depthGrid; getConfig() also exposes
  derived maxAmplitude, minWavelength, maxWavelength, actualSteepnessSum and
  groupCounts.
  HeightOptions: { iterations: number? (fixed-point passes, default 3, clamped
  1..20), polish: boolean? (default true) }.

EXAMPLE
  local OceanWaves = require(game.ReplicatedStorage.OceanWaves)
  local ocean = OceanWaves.createWaveSet("normal", {
      seed = 74021,
      windDirection = math.rad(30),
  })

  -- Synchronize t with a replicated clock (for example workspace:GetServerTimeNow()).
  local now = workspace:GetServerTimeNow()
  local y = OceanWaves.getHeight(ocean, 120.5, -40.2, now)
  local n = OceanWaves.getNormal(ocean, 120.5, -40.2, now)

  -- Per-vertex sampling: paste sampleInto/ocean output into vertex buffers.
  local scratch = OceanWaves.newSampleTable()
  OceanWaves.sampleInto(scratch, ocean, baseX, baseZ, now)
  -- scratch.x, scratch.y, scratch.z, scratch.normal, scratch.tangent,
  -- scratch.bitangent, scratch.jacobian, scratch.foamSource (0..1)

  -- Shallow-water depth hook (studs; return math.huge for no bottom):
  OceanWaves.setDepthAt(ocean, function(x, z)
      return math.clamp(40 - z * 0.15, 2, 1000)
  end)

  -- Studio debugging:
  local report = OceanWaves.selfTest()
  print(report.ok, report.maxHeightError, report.maxNormalError)

PERFORMANCE NOTES
  * sampleSurface accumulates scalars over at most 10 components and performs
    no per-wave table allocations.  With out == nil it allocates one result
    table and three Vector3 values; pass a reusable newSampleTable() (or use
    sampleInto) to remove the table allocation.  Vector3 values are immutable.
  * In deep water (k*d >= 20) the precomputed deep angular frequency is used
    and shoaling arithmetic is skipped.  When depth is constant and deep, the
    depth hook is never called.
  * For a vertex mesh prefer sampleSurface/sampleInto on a regular Lagrangian
    base grid: no inversion is needed and the displaced grid is naturally the
    ocean mesh.  Use getHeight/getNormal/getSurfaceInfo for gameplay objects,
    buoys, particles, or placement at an Eulerian world XZ.
  * getHeight/getSurfaceInfo default to 3 fixed-point passes followed by up to
    2 Newton polish steps (using the analytic horizontal Jacobian).  Pure
    fixed-point iteration contracts at roughly the steepness budget; at
    stormy steepness 3 passes alone can leave ~0.08 stud height error, while
    the polish brings it below 1e-5.  Pass { polish = false } for pure fixed
    point, or adjust { iterations = 2..4 }.
  * Depth callbacks are evaluated once per surface evaluation at the current
    base point.  Analytic normals/Jacobian use the local-depth approximation;
    refraction from a spatial depth gradient (d omega/dx * t) is intentionally
    not differentiated.  Use a deterministic depth field shared by server and
    client for exact agreement.
  * foamSource = smoothstep(clamp((foamThreshold - J) / foamFalloff, 0, 1));
    it is zero for J >= foamThreshold and approaches 1 as J drops.  Defaults
    target only strongly compressed crest regions (roughly 2-20% of area
    depending on preset) so foam texture/particles stay readable.
]]

export type DepthFunction = (x: number, z: number) -> number

export type DepthGridConfig = {
	-- values[row][column]: depth in studs.  Row index maps to Z, column to X.
	-- Depth at a node (column c, row r) is sampled at:
	--   x = originX + (c-1) * cellSize, z = originZ + (r-1) * cellSize
	values: { { number } },
	originX: number?,
	originZ: number?,
	cellSize: number?,
	outsideDepth: number?,
}

export type OceanConfigInput = {
	preset: string?,
	seed: number?,
	waveCount: number?,
	windDirection: number?,
	windSpeed: number?,
	gamma: number?,
	steepness: number?,
	amplitudeScale: number?,
	timeScale: number?,
	seaDepth: number?,
	baseAmplitude: number?,
	peakWavelength: number?,
	maxSteepness: number?,
	perWaveSteepnessCap: number?,
	foamThreshold: number?,
	foamFalloff: number?,
	shoalTransition: number?,
	maxShoalGain: number?,
	shoalSteepnessBoost: number?,
	directionalSpreadPeak: number?,
	depthFunction: DepthFunction?,
	depthGrid: DepthGridConfig?,
}

export type OceanConfig = {
	preset: string,
	seed: number,
	waveCount: number,
	windDirection: number,
	windSpeed: number,
	gamma: number,
	steepness: number,
	amplitudeScale: number,
	timeScale: number,
	seaDepth: number,
	baseAmplitude: number,
	peakWavelength: number,
	maxSteepness: number,
	perWaveSteepnessCap: number,
	foamThreshold: number,
	foamFalloff: number,
	shoalTransition: number,
	maxShoalGain: number,
	shoalSteepnessBoost: number,
	directionalSpreadPeak: number,
	depthFunction: DepthFunction?,
	depthGrid: DepthGridConfig?,
	foamMultiplier: number?, -- sea-state Foam multiplier (StormWaveSet)
	-- Derived from the generated wave set:
	maxAmplitude: number,
	minWavelength: number,
	maxWavelength: number,
	actualSteepnessSum: number,
	groupCounts: { number },
}

export type WavePacket = {
	s0: number, -- along-wind center at t=0 (world studs)
	u0: number, -- cross-wind center (world studs)
	groupSpeed: number, -- envelope group velocity, studs/s along direction
	sigmaAlong: number, -- Gaussian envelope sigma along direction (studs)
	sigmaCross: number, -- Gaussian envelope sigma across direction (studs)
	wrapLength: number, -- repeating along-wind period (studs)
	referenceTime: number?, -- shared epoch at which envelope center is at s0
	key: string?, -- stable packet train key (PrimarySwell / SecondarySwell / LongShelf)
	modDepth: number?, -- slow along-wave amplitude modulation depth (0..0.5)
	modRate: number?, -- modulation spatial rate (rad/stud), integer cycles per wrap
	modPhase: number?, -- modulation phase offset (radians)
}

export type WaveComponent = {
	index: number,
	group: string, -- "swell" | "windsea" | "crosssea" | "chop" | "rogue"
	groupIndex: number, -- 1 = long, 2 = mid, 3 = short
	slot: number, -- 1..group count, ascending wavelength
	wavelength: number, -- studs
	wavenumber: number, -- k = 2*pi/wavelength, radians/stud
	frequencyRatio: number, -- omega_deep / omega_peak
	amplitude: number, -- base amplitude A_i, studs
	directionX: number, -- unit propagation direction X
	directionZ: number, -- unit propagation direction Z
	directionAngle: number, -- atan2(directionZ, directionX), radians
	directionOffset: number, -- signed offset from windDirection, radians
	spreadS: number, -- exponent s in cos^(2s)(delta/2)
	phase: number, -- 0..2*pi
	angularFrequency: number, -- deep-water omega, radians/s
	period: number, -- deep-water period 2*pi/omega, seconds
	effectivePeriod: number?, -- period on the raw clock with timeScale applied
	groupSpeed: number?, -- deep-water group velocity 0.5*omega/k, studs/s
	spectralWeight: number, -- sqrt(JONSWAP shape * omega ratio)
	Q: number, -- Gerstner horizontal coefficient (H_i = Q_i * A_i)
	steepness: number, -- Q_i * k_i * A_i (base share of steepness budget)
	packet: WavePacket?, -- optional localized rogue-wave envelope
	Class: string?, -- multi-scale wave class: "small" | "medium" | "big" | "huge"
	classIndex: number?, -- 1=small, 2=medium, 3=big, 4=huge
	classWeight: number?, -- normalized rarity / steepness weight for the class
	classAmplitude: number?, -- nominal class amplitude before spectral shaping (studs)
	Key: string?, -- stable component key in the shared component bank
	Layer: string?, -- "LongSwell" | "CrossSwell" | "WindSea" | "ShortChop" | "MicroDetail"
	baseAmplitude: number?, -- amplitude at reference sea state before layer multipliers
	escalationWeight: number?, -- rare long-swell set boost weight (0 = not boosted)
}

export type WaveSet = {
	preset: string,
	seed: number,
	waveCount: number,
	config: OceanConfig,
	maxAmplitude: number,
	minWavelength: number,
	maxWavelength: number,
	steepnessSum: number,
	-- Optional multi-scale spectrum metadata (populated by StormWaveSet).
	spectrumHs: number?,
	baseHs: number?,
	totalAmplitude: number?,
	classCounts: { [string]: number }?,
	classWeights: { [string]: number }?,
	classAmplitudes: { [string]: number }?,
	-- Optional dynamic sea-state hook installed by StormWaveSet.  Called with the
	-- shared wave time; updates layer amplitudes/steepness in place without
	-- touching phases.  Returns the new state version number.
	stateSync: ((number, boolean?) -> number?)?,
	-- Internal wave components.  Treat as read-only; use listWaves() for copies.
	_waves: { WaveComponent },
}

export type SurfaceSample = {
	baseX: number, -- Lagrangian base coordinate used for evaluation
	baseZ: number,
	x: number, -- displaced X (or requested world X for Eulerian wrappers)
	y: number, -- surface height / displaced Y, studs
	z: number, -- displaced Z (or requested world Z for Eulerian wrappers)
	normal: Vector3, -- unit geometric normal, +Y up
	tangent: Vector3, -- unit dP/dx
	bitangent: Vector3, -- unit dP/dz
	velocity: Vector3, -- surface particle velocity dP/dt (studs/s), timeScale applied once
	jacobian: number, -- horizontal Jacobian J (positive => no fold/loop)
	foamSource: number, -- 0..1 from J below foamThreshold
	breaking: number, -- 0..1 local crest-compression / breaking estimate (= foamSource)
	foamMask: number, -- 0..1 visual foam eligibility scaled by sea-state Foam
	depth: number, -- local water depth in studs
	iterations: number, -- fixed-point passes used (0 for sampleSurface)
	polishIterations: number, -- Newton polish steps applied
	residual: number, -- Eulerian XZ residual in studs (0 for sampleSurface)
	heightConfidence: number, -- 1 at residual 0, 0 at >= 0.25 stud residual
}

export type HeightOptions = {
	iterations: number?, -- fixed-point passes, default 3, clamped 1..20
	polish: boolean?, -- Newton polish after fixed point, default true
}

export type SelfTestResult = {
	ok: boolean,
	maxHeightError: number,
	maxNormalError: number,
	maxTangentError: number,
	maxJacobianError: number,
	minJacobian: number,
	maxSteepnessSum: number,
	calmRms: number,
	normalRms: number,
	stormyRms: number,
	flatOk: boolean,
	normalOk: boolean,
	jacobianOk: boolean,
	heightOk: boolean,
	steepnessOk: boolean,
	rmsOk: boolean,
	foamRangeOk: boolean,
	foamSeen: boolean,
}

type PresetDef = {
	windSpeed: number,
	gamma: number,
	steepness: number,
	amplitudeScale: number,
	timeScale: number,
	peakWavelength: number,
	foamThreshold: number,
	foamFalloff: number,
	countMix: { number },
	ampMix: { number },
	directionalSpreadPeak: number,
	maxShoalGain: number,
	shoalSteepnessBoost: number,
}

type WaveGroupDef = {
	key: string,
	minWavelength: number,
	maxWavelength: number,
}

-- ---------------------------------------------------------------------------
-- Constants
-- ---------------------------------------------------------------------------

-- Legacy storm-wave gravity: 9.81 / 0.28 = 35.0357 studs/s^2.  PhysicsUnits
-- Path A uses 9.80665 / 0.28 ~= 35.02375 (~0.034% difference); keep this
-- value so existing calibrated spectra, renderer fast path and the sea-state
-- tests remain bit-identical.  Dispersion is deep-water sqrt(g*k).
local GRAVITY: number = 35.0357 -- studs/s^2; 9.81 m/s^2 at 0.28 m per stud
local TWO_PI: number = 2.0 * math.pi

local RNG_MODULUS: number = 4294967296.0 -- 2^32
local RNG_MULTIPLIER: number = 1664525.0
local RNG_INCREMENT: number = 1013904223.0

local DEFAULT_PRESET: string = "normal"
local DEFAULT_SEED: number = 74021
local DEFAULT_WAVE_COUNT: number = 8
local DEFAULT_WIND_DIRECTION: number = 0.47 -- radians (~26.9 deg)
local DEFAULT_BASE_AMPLITUDE: number = 2.1 -- sum of amplitudes at scale 1, studs
local DEFAULT_SEA_DEPTH: number = 1000.0 -- deep for every supported wavelength
local DEFAULT_MAX_STEEPNESS: number = 0.96
local HARD_MAX_STEEPNESS: number = 0.98
local DEFAULT_PER_WAVE_STEEPNESS_CAP: number = 0.25
local DEFAULT_SHOAL_TRANSITION: number = 2.0 -- k*d at which bottom response begins

local DEFAULT_ITERATIONS: number = 3
local MAX_SOLVER_ITERATIONS: number = 20
local MAX_POLISH_STEPS: number = 2
local POLISH_RESIDUAL_TOLERANCE: number = 1.0e-6
local HEIGHT_CONFIDENCE_RESIDUAL: number = 0.25

local SPREAD_S_MIN: number = 1.5
local SPREAD_S_MAX: number = 14.0
local SPREAD_FREQ_FLOOR: number = 0.7
local DIRECTION_MAX_ATTEMPTS: number = 64

local GROUPS: { WaveGroupDef } = {
	{ key = "long", minWavelength = 60.0, maxWavelength = 200.0 },
	{ key = "mid", minWavelength = 18.0, maxWavelength = 50.0 },
	{ key = "short", minWavelength = 3.5, maxWavelength = 12.0 },
}

-- windSpeed: studs/s.  countMix / ampMix: {long, mid, short} fractions summing
-- to 1.  peakWavelength defines omega_p = sqrt(g * 2*pi / peakWavelength).
-- gamma > 1 sharpens the spectral peak; gamma = 1 is Pierson-Moskowitz.
local PRESETS: { [string]: PresetDef } = {
	calm = {
		windSpeed = 20.0, -- ~5.6 m/s
		gamma = 3.6,
		steepness = 0.52,
		amplitudeScale = 0.45,
		timeScale = 0.90,
		peakWavelength = 140.0,
		foamThreshold = 0.68,
		foamFalloff = 0.22,
		countMix = { 0.50, 0.30, 0.20 },
		ampMix = { 0.66, 0.24, 0.10 },
		directionalSpreadPeak = 8.0,
		maxShoalGain = 1.40,
		shoalSteepnessBoost = 0.25,
	},
	normal = {
		windSpeed = 34.0, -- ~9.5 m/s
		gamma = 3.3,
		steepness = 0.64,
		amplitudeScale = 1.0,
		timeScale = 1.0,
		peakWavelength = 115.0,
		foamThreshold = 0.72,
		foamFalloff = 0.26,
		countMix = { 0.375, 0.375, 0.25 },
		ampMix = { 0.58, 0.27, 0.15 },
		directionalSpreadPeak = 5.0,
		maxShoalGain = 1.55,
		shoalSteepnessBoost = 0.35,
	},
	stormy = {
		windSpeed = 58.0, -- ~16.2 m/s
		gamma = 2.4,
		steepness = 0.78,
		amplitudeScale = 1.75,
		timeScale = 1.12,
		peakWavelength = 135.0,
		foamThreshold = 0.80,
		foamFalloff = 0.30,
		countMix = { 0.30, 0.35, 0.35 },
		ampMix = { 0.46, 0.29, 0.25 },
		directionalSpreadPeak = 3.2,
		maxShoalGain = 1.70,
		shoalSteepnessBoost = 0.45,
	},
}

-- ---------------------------------------------------------------------------
-- Small numeric / table helpers
-- ---------------------------------------------------------------------------

local function optionalNumber(value: number?, fallback: number): number
	if value == nil then
		return fallback
	end
	if value ~= value or math.abs(value) == math.huge then
		return fallback
	end
	return value
end

local function smoothstep01(value: number): number
	local x: number = math.clamp(value, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
end

local function copyDepthGrid(grid: DepthGridConfig?): DepthGridConfig?
	if grid == nil then
		return nil
	end
	local copiedValues: { { number } } = {}
	for r = 1, #grid.values do
		local row = grid.values[r]
		local newRow: { number } = {}
		for c = 1, #row do
			newRow[c] = row[c]
		end
		copiedValues[r] = newRow
	end
	return {
		values = copiedValues,
		originX = grid.originX,
		originZ = grid.originZ,
		cellSize = grid.cellSize,
		outsideDepth = grid.outsideDepth,
	}
end

-- ---------------------------------------------------------------------------
-- Deterministic PRNG, spectrum and directional sampling
-- ---------------------------------------------------------------------------

-- 32-bit Numerical Recipes LCG.  The largest intermediate product is below
-- 2^53, so IEEE doubles represent every step exactly and Lua/Python agree.
-- Returns (newState, unitRandom in [0, 1)).
local function nextRandom(state: number): (number, number)
	local nextState: number = (RNG_MULTIPLIER * state + RNG_INCREMENT) % RNG_MODULUS
	return nextState, nextState / RNG_MODULUS
end

-- Largest-remainder allocation of waveCount across {long, mid, short}.
local function allocateGroupCounts(n: number, mix: { number }): { number }
	local counts: { number } = { 0, 0, 0 }
	local fracs: { number } = { 0.0, 0.0, 0.0 }
	local used: number = 0
	for i = 1, 3 do
		local raw: number = mix[i] * n
		local floorValue: number = math.floor(raw)
		counts[i] = floorValue
		fracs[i] = raw - floorValue
		used += floorValue
	end
	local remaining: number = n - used
	while remaining > 0 do
		local best: number = 1
		for i = 2, 3 do
			if fracs[i] > fracs[best] + 1.0e-12 then
				best = i
			end
		end
		counts[best] += 1
		fracs[best] = -1.0
		remaining -= 1
	end
	for i = 1, 3 do
		if counts[i] < 1 then
			local donor: number = 1
			for j = 2, 3 do
				if counts[j] > counts[donor] then
					donor = j
				end
			end
			counts[donor] -= 1
			counts[i] += 1
		end
	end
	return counts
end

-- JONSWAP shape at r = omega / omega_p.  The peak enhancement
-- exp(-(r-1)^2 / (2*sigma^2)) uses sigma = 0.07 below the peak and 0.09 above.
-- Setting gamma = 1 leaves the Pierson-Moskowitz base r^-5 * exp(-1.25*r^-4).
local function jonswapShape(r: number, gamma: number): number
	local sigma: number = if r <= 1.0 then 0.07 else 0.09
	local offset: number = r - 1.0
	local peak: number = math.exp(-(offset * offset) / (2.0 * sigma * sigma))
	local base: number = (r ^ (-5.0)) * math.exp(-1.25 * (r ^ (-4.0)))
	return base * (gamma ^ peak)
end

-- Rejection sample delta from p(delta) proportional to cos^(2s)(delta/2)
-- over [-pi, pi).  Returns (newState, delta).
local function sampleDirectionOffset(state: number, spreadS: number): (number, number)
	local delta: number = 0.0
	local accepted: boolean = false
	for _ = 1, DIRECTION_MAX_ATTEMPTS do
		local u: number
		local v: number
		state, u = nextRandom(state)
		state, v = nextRandom(state)
		delta = (u * 2.0 - 1.0) * math.pi
		local probability: number = ((1.0 + math.cos(delta)) * 0.5) ^ spreadS
		if v <= probability then
			accepted = true
			break
		end
	end
	if not accepted then
		delta = delta / (1.0 + math.sqrt(spreadS))
	end
	return state, delta
end

-- ---------------------------------------------------------------------------
-- Config resolution
-- ---------------------------------------------------------------------------

local function resolveConfig(presetName: string, opts: OceanConfigInput?): (OceanConfig, PresetDef)
	local key: string = string.lower(presetName)
	local preset = PRESETS[key]
	if preset == nil then
		error(
			"OceanWaves: unknown preset '"
				.. tostring(presetName)
				.. "'. Expected 'calm', 'normal' or 'stormy'.",
			3
		)
	end

	local input: OceanConfigInput = if opts ~= nil then opts else {}

	local maxSteepness: number = math.clamp(
		optionalNumber(input.maxSteepness, DEFAULT_MAX_STEEPNESS),
		0.05,
		HARD_MAX_STEEPNESS
	)
	local windSpeed: number = math.max(0.001, optionalNumber(input.windSpeed, preset.windSpeed))
	local windRatio: number = windSpeed / preset.windSpeed
	local defaultSpreadPeak: number = preset.directionalSpreadPeak / math.sqrt(math.max(windRatio, 1.0e-3))
	local spreadPeak: number = math.clamp(
		optionalNumber(input.directionalSpreadPeak, defaultSpreadPeak),
		1.0,
		14.0
	)
	local waveCountValue: number = optionalNumber(input.waveCount, DEFAULT_WAVE_COUNT)
	local waveCount: number = math.clamp(math.floor(waveCountValue + 0.5), 6, 10)

	local seedValue: number = optionalNumber(input.seed, DEFAULT_SEED)
	local seed: number = math.floor(seedValue) % RNG_MODULUS
	if seed < 0.0 then
		seed += RNG_MODULUS
	end

	local config: OceanConfig = {
		preset = key,
		seed = seed,
		waveCount = waveCount,
		windDirection = optionalNumber(input.windDirection, DEFAULT_WIND_DIRECTION),
		windSpeed = windSpeed,
		gamma = math.clamp(optionalNumber(input.gamma, preset.gamma), 1.0, 10.0),
		steepness = math.clamp(optionalNumber(input.steepness, preset.steepness), 0.0, maxSteepness),
		amplitudeScale = math.max(0.0, optionalNumber(input.amplitudeScale, preset.amplitudeScale)),
		timeScale = math.max(0.0, optionalNumber(input.timeScale, preset.timeScale)),
		seaDepth = math.max(0.0, optionalNumber(input.seaDepth, DEFAULT_SEA_DEPTH)),
		baseAmplitude = math.max(0.0, optionalNumber(input.baseAmplitude, DEFAULT_BASE_AMPLITUDE)),
		peakWavelength = math.clamp(
			optionalNumber(input.peakWavelength, preset.peakWavelength),
			1.0,
			100000.0
		),
		maxSteepness = maxSteepness,
		perWaveSteepnessCap = math.clamp(
			optionalNumber(input.perWaveSteepnessCap, DEFAULT_PER_WAVE_STEEPNESS_CAP),
			0.01,
			0.5
		),
		foamThreshold = math.clamp(
			optionalNumber(input.foamThreshold, preset.foamThreshold),
			0.0,
			1.0
		),
		foamFalloff = math.clamp(optionalNumber(input.foamFalloff, preset.foamFalloff), 0.01, 2.0),
		shoalTransition = math.clamp(
			optionalNumber(input.shoalTransition, DEFAULT_SHOAL_TRANSITION),
			0.1,
			20.0
		),
		maxShoalGain = math.clamp(
			optionalNumber(input.maxShoalGain, preset.maxShoalGain),
			1.0,
			4.0
		),
		shoalSteepnessBoost = math.clamp(
			optionalNumber(input.shoalSteepnessBoost, preset.shoalSteepnessBoost),
			0.0,
			2.0
		),
		directionalSpreadPeak = spreadPeak,
		depthFunction = input.depthFunction,
		depthGrid = copyDepthGrid(input.depthGrid),
		maxAmplitude = 0.0,
		minWavelength = 0.0,
		maxWavelength = 0.0,
		actualSteepnessSum = 0.0,
		groupCounts = { 0, 0, 0 },
	}
	return config, preset
end

-- ---------------------------------------------------------------------------
-- Wave-set generation
-- ---------------------------------------------------------------------------

local function createWaveSet(presetName: string, opts: OceanConfigInput?): WaveSet
	local cfg, preset = resolveConfig(presetName, opts)
	local n: number = cfg.waveCount
	local counts: { number } = allocateGroupCounts(n, preset.countMix)
	for i = 1, 3 do
		cfg.groupCounts[i] = counts[i]
	end

	local state: number = cfg.seed
	local omegaPeak: number = math.sqrt(GRAVITY * TWO_PI / cfg.peakWavelength)
	local waves: { WaveComponent } = {}

	for groupIndex = 1, 3 do
		local groupDef: WaveGroupDef = GROUPS[groupIndex]
		local count: number = counts[groupIndex]
		local logMin: number = math.log(groupDef.minWavelength)
		local logSpan: number = math.log(groupDef.maxWavelength / groupDef.minWavelength)

		for slot = 1, count do
			local uWavelength: number
			state, uWavelength = nextRandom(state)
			-- Stratified log-uniform wavelength with seeded jitter inside its slot.
			local q: number = (slot - 1 + 0.2 + 0.6 * uWavelength) / count
			local wavelength: number = math.exp(logMin + logSpan * q)
			local wavenumber: number = TWO_PI / wavelength
			local omegaDeep: number = math.sqrt(GRAVITY * wavenumber)
			local r: number = omegaDeep / omegaPeak

			-- Directional spread tightens toward long swell and widens for chop.
			local freqRatio: number = math.max(r, SPREAD_FREQ_FLOOR)
			local spreadS: number = math.clamp(
				cfg.directionalSpreadPeak * (freqRatio ^ (-2.0)),
				SPREAD_S_MIN,
				SPREAD_S_MAX
			)
			local delta: number
			state, delta = sampleDirectionOffset(state, spreadS)

			local uPhase: number
			state, uPhase = nextRandom(state)
			local phase: number = uPhase * TWO_PI

			local directionAngle: number = cfg.windDirection + delta
			local directionX: number = math.cos(directionAngle)
			local directionZ: number = math.sin(directionAngle)
			local shape: number = jonswapShape(r, cfg.gamma)
			-- Log-spaced frequency bins contribute amplitude ~ sqrt(S(omega)*omega).
			local spectralWeight: number = math.sqrt(shape * math.max(r, 1.0e-9))

			waves[#waves + 1] = {
				index = #waves + 1,
				group = groupDef.key,
				groupIndex = groupIndex,
				slot = slot,
				wavelength = wavelength,
				wavenumber = wavenumber,
				frequencyRatio = r,
				amplitude = 0.0,
				directionX = directionX,
				directionZ = directionZ,
				directionAngle = math.atan2(directionZ, directionX),
				directionOffset = delta,
				spreadS = spreadS,
				phase = phase,
				angularFrequency = omegaDeep,
				period = TWO_PI / omegaDeep,
				spectralWeight = spectralWeight,
				Q = 0.0,
				steepness = 0.0,
			}
		end
	end

	-- 1. Distribute each group's amplitude budget by JONSWAP spectral weight.
	for groupIndex = 1, 3 do
		local weightSum: number = 0.0
		for i = 1, #waves do
			local wave = waves[i]
			if wave.groupIndex == groupIndex then
				weightSum += wave.spectralWeight
			end
		end
		local groupAmplitude: number = cfg.amplitudeScale * cfg.baseAmplitude * preset.ampMix[groupIndex]
		local count: number = counts[groupIndex]
		local fallbackShare: number = if count > 0 then 1.0 / count else 0.0
		for i = 1, #waves do
			local wave = waves[i]
			if wave.groupIndex == groupIndex then
				local share: number = if weightSum > 0.0 then wave.spectralWeight / weightSum else fallbackShare
				wave.amplitude = groupAmplitude * share
			end
		end
	end

	-- 2. Allocate steepness proportionally to physical steepness k*A, then cap
	--    each component so sum(Q_i*k_i*A_i) <= steepness <= maxSteepness <= 0.98.
	local totalPhysical: number = 0.0
	for i = 1, #waves do
		local wave = waves[i]
		totalPhysical += wave.wavenumber * wave.amplitude
	end

	local steepnessSum: number = 0.0
	local maxAmplitude: number = 0.0
	local minWavelength: number = math.huge
	local maxWavelength: number = 0.0
	for i = 1, #waves do
		local wave = waves[i]
		local physical: number = wave.wavenumber * wave.amplitude
		if totalPhysical > 1.0e-12 and physical > 1.0e-12 and cfg.steepness > 0.0 then
			local rawSteepness: number = cfg.steepness * physical / totalPhysical
			local steepness: number = math.min(rawSteepness, cfg.perWaveSteepnessCap)
			wave.steepness = steepness
			wave.Q = steepness / physical
		else
			wave.steepness = 0.0
			wave.Q = 0.0
		end
		steepnessSum += wave.steepness
		if wave.amplitude > maxAmplitude then
			maxAmplitude = wave.amplitude
		end
		if wave.wavelength < minWavelength then
			minWavelength = wave.wavelength
		end
		if wave.wavelength > maxWavelength then
			maxWavelength = wave.wavelength
		end
	end

	cfg.maxAmplitude = maxAmplitude
	cfg.minWavelength = minWavelength
	cfg.maxWavelength = maxWavelength
	cfg.actualSteepnessSum = steepnessSum

	return {
		preset = cfg.preset,
		seed = cfg.seed,
		waveCount = cfg.waveCount,
		config = cfg,
		maxAmplitude = maxAmplitude,
		minWavelength = minWavelength,
		maxWavelength = maxWavelength,
		steepnessSum = steepnessSum,
		_waves = waves,
	}
end

local function new(config: OceanConfigInput?): WaveSet
	local presetName: string = DEFAULT_PRESET
	if config ~= nil and config.preset ~= nil then
		presetName = config.preset
	end
	return createWaveSet(presetName, config)
end

-- ---------------------------------------------------------------------------
-- Depth field
-- ---------------------------------------------------------------------------

local function sampleDepthGrid(grid: DepthGridConfig, x: number, z: number, fallback: number): number
	local values = grid.values
	local rows: number = #values
	if rows == 0 then
		return fallback
	end
	local firstRow = values[1]
	if firstRow == nil then
		return fallback
	end
	local cols: number = #firstRow
	if cols == 0 then
		return fallback
	end

	local cellSize: number = grid.cellSize or 1.0
	if cellSize <= 0.0 then
		cellSize = 1.0
	end
	local originX: number = grid.originX or 0.0
	local originZ: number = grid.originZ or 0.0
	local gx: number = (x - originX) / cellSize
	local gz: number = (z - originZ) / cellSize
	if gx < 0.0 or gz < 0.0 or gx > cols - 1 or gz > rows - 1 then
		local outside: number? = grid.outsideDepth
		if outside ~= nil and outside == outside and math.abs(outside) ~= math.huge then
			return math.max(0.0, outside)
		end
		return fallback
	end

	local x0: number = math.floor(gx)
	local z0: number = math.floor(gz)
	local x1: number = math.min(x0 + 1, cols - 1)
	local z1: number = math.min(z0 + 1, rows - 1)
	local tx: number = gx - x0
	local tz: number = gz - z0

	local row0 = values[z0 + 1]
	local row1 = values[z1 + 1]
	local v00: number = row0[x0 + 1]
	local v10: number = row0[x1 + 1]
	local v01: number = row1[x0 + 1]
	local v11: number = row1[x1 + 1]
	local depth: number = (v00 * (1.0 - tx) + v10 * tx) * (1.0 - tz)
		+ (v01 * (1.0 - tx) + v11 * tx) * tz
	return math.max(0.0, depth)
end

local function resolveDepth(cfg: OceanConfig, x: number, z: number): number
	local depthFn: DepthFunction? = cfg.depthFunction
	if depthFn ~= nil then
		local d: number = depthFn(x, z)
		if d ~= d or math.abs(d) == math.huge then
			return cfg.seaDepth
		end
		if d < 0.0 then
			return 0.0
		end
		return d
	end
	local grid: DepthGridConfig? = cfg.depthGrid
	if grid ~= nil then
		return sampleDepthGrid(grid, x, z, cfg.seaDepth)
	end
	return cfg.seaDepth
end

local function setDepthAt(waveSet: WaveSet, depthFunction: DepthFunction?): WaveSet
	waveSet.config.depthFunction = depthFunction
	return waveSet
end

-- ---------------------------------------------------------------------------
-- Analytic Gerstner evaluator
-- ---------------------------------------------------------------------------

-- Returns:
--   dispX, dispY, dispZ,
--   dY/dx (yx), dY/dz (yz),
--   dx'/dx (xx), dx'/dz (xz), dz'/dx (zx), dz'/dz (zz),
--   vx, vy, vz (dP/dt),
--   local depth.
-- xx and zz include the identity term (start at 1, subtract contraction).
local function evaluate(
	waveSet: WaveSet,
	baseX: number,
	baseZ: number,
	t: number,
	needNormal: boolean,
	needVelocity: boolean,
	needHorizontalJacobian: boolean
): (number, number, number, number, number, number, number, number, number, number, number, number, number)
	local cfg: OceanConfig = waveSet.config
	if waveSet.stateSync ~= nil then
		waveSet.stateSync(t, false)
	end
	local waves: { WaveComponent } = waveSet._waves
	local depth: number = resolveDepth(cfg, baseX, baseZ)
	-- Shared wave clock: t is RAW server time; timeScale is applied exactly
	-- once here to phase and again only to the matching omega in velocity.
	-- Callers (renderer, WaterSurfaceSampler, foam) must pass raw time.
	local tScaled: number = t * cfg.timeScale
	local transition: number = cfg.shoalTransition
	local baseSteepnessSum: number = waveSet.steepnessSum

	-- Pass 1: only when at least one wave feels the bottom, find the horizontal
	-- steepness scale that keeps the shallow-water total within budget.
	local rawSteepnessSum: number = 0.0
	local maxShoal: number = 0.0
	local anyShoal: boolean = false
	for i = 1, #waves do
		local wave = waves[i]
		local kd: number = wave.wavenumber * depth
		if kd < transition then
			local shoal: number = smoothstep01(1.0 - kd / transition)
			local ampGain: number = 1.0 + (cfg.maxShoalGain - 1.0) * shoal
			local steepGain: number = 1.0 + cfg.shoalSteepnessBoost * shoal
			rawSteepnessSum += wave.steepness * ampGain * steepGain
			if shoal > maxShoal then
				maxShoal = shoal
			end
			anyShoal = true
		else
			rawSteepnessSum += wave.steepness
		end
	end

	local steepnessScale: number = 1.0
	if anyShoal and rawSteepnessSum > 0.0 and maxShoal > 0.0 then
		local allowed: number = baseSteepnessSum + (cfg.maxSteepness - baseSteepnessSum) * maxShoal
		if rawSteepnessSum > allowed then
			steepnessScale = allowed / rawSteepnessSum
		end
	end

	local dispX: number = 0.0
	local dispY: number = 0.0
	local dispZ: number = 0.0
	local yx: number = 0.0
	local yz: number = 0.0
	local xx: number = 1.0
	local zz: number = 1.0
	local xz: number = 0.0
	local zx: number = 0.0
	local vx: number = 0.0
	local vy: number = 0.0
	local vz: number = 0.0
	local wantHorizontal: boolean = needNormal or needHorizontalJacobian

	for i = 1, #waves do
		local wave = waves[i]
		local k: number = wave.wavenumber
		local kd: number = k * depth
		local amplitude: number = wave.amplitude
		local steepness: number = wave.steepness
		local packet = wave.packet
		local dirX: number = wave.directionX
		local dirZ: number = wave.directionZ

		-- Localized wave-packet envelope (rare rogue swell).  It moves at the
		-- deep-water group speed while the carrier phase advances at omega/k.
		-- The envelope and its XZ gradient multiply the component's amplitude and
		-- steepness consistently so normals/Jacobian stay coherent in slow paths.
		local env: number = 1.0
		local envDx: number = 0.0
		local envDz: number = 0.0
		if packet ~= nil then
			local s: number = dirX * baseX + dirZ * baseZ
			local u: number = -dirZ * baseX + dirX * baseZ
			local wrapLen: number = math.max(packet.wrapLength, 1.0)
			local tRef: number = (packet.referenceTime or 0.0) * cfg.timeScale
			local rel: number = (s - packet.s0 - packet.groupSpeed * (tScaled - tRef)) / wrapLen
			rel -= math.floor(rel)
			local sRel: number = (rel - 0.5) * wrapLen
			local uRel: number = u - packet.u0
			local invSA: number = 1.0 / math.max(packet.sigmaAlong, 1.0)
			local invSC: number = 1.0 / math.max(packet.sigmaCross, 1.0)
			local a: number = sRel * invSA
			local b: number = uRel * invSC
			local baseEnv: number = math.exp(-(a * a + b * b))
			local modDepth: number = packet.modDepth or 0.0
			local modRate: number = packet.modRate or 0.0
			local mod: number = 1.0
			local dModDs: number = 0.0
			if modDepth ~= 0.0 and modRate ~= 0.0 then
				local modArg: number = modRate * sRel + (packet.modPhase or 0.0)
				mod = 1.0 + modDepth * math.sin(modArg)
				dModDs = modDepth * modRate * math.cos(modArg)
			end
			local e: number = baseEnv * mod
			env = e
			if wantHorizontal then
				local dEdS: number = baseEnv * (-2.0 * a * invSA) * mod + baseEnv * dModDs
				local dEdU: number = baseEnv * (-2.0 * b * invSC) * mod
				envDx = dEdS * dirX - dEdU * dirZ
				envDz = dEdS * dirZ + dEdU * dirX
			end
		end

		if kd < transition then
			local shoal: number = smoothstep01(1.0 - kd / transition)
			local ampGain: number = 1.0 + (cfg.maxShoalGain - 1.0) * shoal
			local steepGain: number = 1.0 + cfg.shoalSteepnessBoost * shoal
			amplitude = amplitude * ampGain
			steepness = math.min(
				steepness * ampGain * steepGain * steepnessScale,
				cfg.perWaveSteepnessCap
			)
		elseif steepnessScale < 1.0 then
			-- The budget scale applies to every component, including those still
			-- in deep water, so the total stays within the allowed budget.
			steepness = math.min(steepness * steepnessScale, cfg.perWaveSteepnessCap)
		end

		local amplitudeBase: number = amplitude
		local steepnessBase: number = steepness
		if packet ~= nil then
			amplitude = amplitude * env
			steepness = steepness * env
		end
		local horizontal: number = steepness / k

		local omega: number
		if kd < transition then
			-- Inside the shoal band blend deep -> shallow dispersion smoothly with
			-- the same shoal weight used for amplitude/steepness. At kd == transition
			-- the weight is 0 and omega equals deep angularFrequency exactly, so
			-- deep-water fast evaluators match at the shoal-band boundary.
			local shoal: number = smoothstep01(1.0 - kd / transition)
			local omegaShallow: number = math.sqrt(GRAVITY * k * math.tanh(math.max(kd, 1.0e-6)))
			omega = wave.angularFrequency + (omegaShallow - wave.angularFrequency) * shoal
		else
			omega = wave.angularFrequency
		end

		local theta: number = k * (dirX * baseX + dirZ * baseZ)
			- omega * tScaled
			+ wave.phase
			+ (wave.phaseCorrection or 0)
		local sinTheta: number = math.sin(theta)
		local cosTheta: number = math.cos(theta)

		dispX += horizontal * dirX * cosTheta
		dispY += amplitude * sinTheta
		dispZ += horizontal * dirZ * cosTheta

		if wantHorizontal then
			local sinned: number = steepness * sinTheta
			local dx2: number = dirX * dirX
			local dz2: number = dirZ * dirZ
			local dxdz: number = dirX * dirZ
			-- d(x')/dx = 1 - sum(Q*k*A*Dx^2*sin(theta)) (+ packet envelope-gradient terms).
			xx -= sinned * dx2
			xz -= sinned * dxdz
			zx -= sinned * dxdz
			zz -= sinned * dz2
			if packet ~= nil then
				local horizontalBase: number = steepnessBase / k
				xx += horizontalBase * dirX * envDx * cosTheta
				xz += horizontalBase * dirX * envDz * cosTheta
				zx += horizontalBase * dirZ * envDx * cosTheta
				zz += horizontalBase * dirZ * envDz * cosTheta
			end
			if needNormal then
				local ampKcos: number = amplitude * k * cosTheta
				yx += ampKcos * dirX
				yz += ampKcos * dirZ
				if packet ~= nil then
					local envSin: number = amplitudeBase * sinTheta
					yx += envSin * envDx
					yz += envSin * envDz
				end
			end
		end

		if needVelocity then
			local omegaScaled: number = omega * cfg.timeScale
			local hOmegaSin: number = horizontal * omegaScaled * sinTheta
			vx += dirX * hOmegaSin
			vz += dirZ * hOmegaSin
			vy -= amplitude * omegaScaled * cosTheta
		end
	end

	return dispX, dispY, dispZ, yx, yz, xx, xz, zx, zz, vx, vy, vz, depth
end

local function foamFromJacobian(jacobian: number, cfg: OceanConfig): number
	local threshold: number = cfg.foamThreshold
	if jacobian >= threshold or threshold <= 0.0 then
		return 0.0
	end
	local t: number = math.clamp((threshold - jacobian) / math.max(cfg.foamFalloff, 1.0e-4), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
end

local function heightConfidenceFromResidual(residual: number): number
	return math.clamp(1.0 - residual / HEIGHT_CONFIDENCE_RESIDUAL, 0.0, 1.0)
end

-- ---------------------------------------------------------------------------
-- Public sampling API
-- ---------------------------------------------------------------------------

local function newSampleTable(): SurfaceSample
	return {
		baseX = 0.0,
		baseZ = 0.0,
		x = 0.0,
		y = 0.0,
		z = 0.0,
		normal = Vector3.new(0.0, 1.0, 0.0),
		tangent = Vector3.new(1.0, 0.0, 0.0),
		bitangent = Vector3.new(0.0, 0.0, 1.0),
		velocity = Vector3.new(0.0, 0.0, 0.0),
		jacobian = 1.0,
		foamSource = 0.0,
		breaking = 0.0,
		foamMask = 0.0,
		depth = 0.0,
		iterations = 0,
		polishIterations = 0,
		residual = 0.0,
		heightConfidence = 1.0,
	}
end

-- Sample the displaced Gerstner surface at Lagrangian base coordinates (x, z).
-- Pass a reusable out table from newSampleTable() to avoid table allocation.
local function sampleSurface(
	waveSet: WaveSet,
	x: number,
	z: number,
	t: number,
	out: SurfaceSample?
): SurfaceSample
	local cfg: OceanConfig = waveSet.config
	local dx, dy, dz, yx, yz, xx, xz, zx, zz, vx, vy, vz, depth =
		evaluate(waveSet, x, z, t, true, true, false)

	-- dP/dx = (x'_x, y'_x, z'_x); dP/dz = (x'_z, y'_z, z'_z).
	-- Roblox cross product: dPdz x dPdx gives +Y for flat water.
	local dPdx: Vector3 = Vector3.new(xx, yx, zx)
	local dPdz: Vector3 = Vector3.new(xz, yz, zz)
	local normal: Vector3 = dPdz:Cross(dPdx).Unit
	local tangent: Vector3 = dPdx.Unit
	local bitangent: Vector3 = dPdz.Unit
	local velocity: Vector3 = Vector3.new(vx, vy, vz)
	local jacobian: number = xx * zz - xz * zx
	local foamSource: number = foamFromJacobian(jacobian, cfg)
	local breaking: number = foamSource
	local foamMask: number = math.clamp(foamSource * (cfg.foamMultiplier or 1.0), 0.0, 1.0)

	local result: SurfaceSample
	if out == nil then
		result = ({} :: SurfaceSample)
	else
		result = out
	end
	result.baseX = x
	result.baseZ = z
	result.x = x + dx
	result.y = dy
	result.z = z + dz
	result.normal = normal
	result.tangent = tangent
	result.bitangent = bitangent
	result.velocity = velocity
	result.jacobian = jacobian
	result.foamSource = foamSource
	result.breaking = breaking
	result.foamMask = foamMask
	result.depth = depth
	result.iterations = 0
	result.polishIterations = 0
	result.residual = 0.0
	result.heightConfidence = 1.0
	return result
end

-- Out-first form for tight loops.  out should come from newSampleTable() (any
-- table is filled completely and returned).
local function sampleInto(
	out: SurfaceSample,
	waveSet: WaveSet,
	x: number,
	z: number,
	t: number
): SurfaceSample
	return sampleSurface(waveSet, x, z, t, out)
end

local function resolveSolverOptions(opts: HeightOptions?): (number, boolean)
	local iterations: number = DEFAULT_ITERATIONS
	local polish: boolean = true
	if opts ~= nil then
		local rawIterations: number? = opts.iterations
		if rawIterations ~= nil and rawIterations == rawIterations and math.abs(rawIterations) ~= math.huge then
			iterations = math.floor(rawIterations)
		end
		local rawPolish: boolean? = opts.polish
		if rawPolish ~= nil then
			polish = rawPolish
		end
	end
	return math.clamp(iterations, 1, MAX_SOLVER_ITERATIONS), polish
end

-- Invert horizontal displacement: solve p + D(p) = target in XZ.
-- Fixed point: p <- target - D(p).  The optional Newton polish uses the
-- analytic horizontal Jacobian of p + D(p), removing contraction residual.
-- Returns baseX, baseZ, fixedPointIterations, polishIterations.
local function invertHorizontal(
	waveSet: WaveSet,
	targetX: number,
	targetZ: number,
	t: number,
	opts: HeightOptions?
): (number, number, number, number)
	local iterations, polish = resolveSolverOptions(opts)

	local px: number = targetX
	local pz: number = targetZ
	for _ = 1, iterations do
		local dx, _, dz = evaluate(waveSet, px, pz, t, false, false, false)
		px = targetX - dx
		pz = targetZ - dz
	end

	local polishUsed: number = 0
	if polish then
		local prevPx: number = px
		local prevPz: number = pz
		local prevResidual: number = math.huge
		for _ = 1, MAX_POLISH_STEPS do
			local dx, _, dz, _, _, xx, xz, zx, zz =
				evaluate(waveSet, px, pz, t, false, false, true)
			local fx: number = px + dx - targetX
			local fz: number = pz + dz - targetZ
			local residual: number = math.sqrt(fx * fx + fz * fz)

			if polishUsed > 0 and residual > prevResidual then
				px = prevPx
				pz = prevPz
				polishUsed -= 1
				break
			end
			if residual <= POLISH_RESIDUAL_TOLERANCE then
				break
			end

			local det: number = xx * zz - xz * zx
			if math.abs(det) <= 1.0e-9 then
				break
			end
			local stepX: number = (zz * fx - xz * fz) / det
			local stepZ: number = (-zx * fx + xx * fz) / det
			prevPx = px
			prevPz = pz
			prevResidual = residual
			px -= stepX
			pz -= stepZ
			polishUsed += 1
		end
	end

	return px, pz, iterations, polishUsed
end

-- Eulerian height at world XZ: returns y of the surface whose displaced XZ is (x, z).
local function getHeight(waveSet: WaveSet, x: number, z: number, t: number, opts: HeightOptions?): number
	local px, pz = invertHorizontal(waveSet, x, z, t, opts)
	local _, dy = evaluate(waveSet, px, pz, t, false, false, false)
	return dy
end

-- Eulerian +Y geometric normal at world XZ.
local function getNormal(waveSet: WaveSet, x: number, z: number, t: number, opts: HeightOptions?): Vector3
	local px, pz = invertHorizontal(waveSet, x, z, t, opts)
	local _, _, _, yx, yz, xx, xz, zx, zz = evaluate(waveSet, px, pz, t, true, false, false)
	local dPdx: Vector3 = Vector3.new(xx, yx, zx)
	local dPdz: Vector3 = Vector3.new(xz, yz, zz)
	return dPdz:Cross(dPdx).Unit
end

-- Surface particle velocity dP/dt (studs/s) at world XZ, including timeScale.
-- This is the Gerstner orbital velocity of the material point at that XZ,
-- not net mass transport or wind drift.
local function getFlow(waveSet: WaveSet, x: number, z: number, t: number, opts: HeightOptions?): Vector3
	local px, pz = invertHorizontal(waveSet, x, z, t, opts)
	local _, _, _, _, _, _, _, _, _, vx, vy, vz = evaluate(waveSet, px, pz, t, false, true, false)
	return Vector3.new(vx, vy, vz)
end

-- Fused Eulerian surface state at world XZ: ONE horizontal inversion plus ONE
-- evaluate pass requesting normal, velocity and horizontal Jacobian together.
-- x/z are the requested world coordinates; baseX/baseZ hold the inverted
-- Lagrangian base point; residual is the horizontal error of p + D(p) - target.
local function getSurfaceState(
	waveSet: WaveSet,
	x: number,
	z: number,
	t: number,
	opts: HeightOptions?,
	out: SurfaceSample?
): SurfaceSample
	local cfg: OceanConfig = waveSet.config
	local px, pz, iterations, polishUsed = invertHorizontal(waveSet, x, z, t, opts)
	local dx, dy, dz, yx, yz, xx, xz, zx, zz, vx, vy, vz, depth =
		evaluate(waveSet, px, pz, t, true, true, true)

	-- dP/dx = (x'_x, y'_x, z'_x); dP/dz = (x'_z, y'_z, z'_z).
	-- Roblox cross product: dPdz x dPdx gives +Y for flat water.
	local dPdx: Vector3 = Vector3.new(xx, yx, zx)
	local dPdz: Vector3 = Vector3.new(xz, yz, zz)
	local normal: Vector3 = dPdz:Cross(dPdx).Unit
	local jacobian: number = xx * zz - xz * zx
	local foamSource: number = foamFromJacobian(jacobian, cfg)
	local foamMask: number = math.clamp(foamSource * (cfg.foamMultiplier or 1.0), 0.0, 1.0)
	local residualX: number = px + dx - x
	local residualZ: number = pz + dz - z
	local residual: number = math.sqrt(residualX * residualX + residualZ * residualZ)

	local result: SurfaceSample
	if out == nil then
		result = ({} :: SurfaceSample)
	else
		result = out
	end
	result.baseX = px
	result.baseZ = pz
	result.x = x
	result.y = dy
	result.z = z
	result.normal = normal
	result.tangent = dPdx.Unit
	result.bitangent = dPdz.Unit
	result.velocity = Vector3.new(vx, vy, vz)
	result.jacobian = jacobian
	result.foamSource = foamSource
	result.breaking = foamSource
	result.foamMask = foamMask
	result.depth = depth
	result.iterations = iterations
	result.polishIterations = polishUsed
	result.residual = residual
	result.heightConfidence = heightConfidenceFromResidual(residual)
	return result
end

-- Backwards-compatible Eulerian sample: legacy inversion + sampleSurface path.
local function getSurfaceInfo(
	waveSet: WaveSet,
	x: number,
	z: number,
	t: number,
	opts: HeightOptions?,
	out: SurfaceSample?
): SurfaceSample
	local px, pz, iterations, polishUsed = invertHorizontal(waveSet, x, z, t, opts)
	local result: SurfaceSample = sampleSurface(waveSet, px, pz, t, out)
	local displacedX: number = result.x
	local displacedZ: number = result.z
	local residual: number = math.sqrt((displacedX - x) * (displacedX - x) + (displacedZ - z) * (displacedZ - z))
	result.x = x
	result.z = z
	result.iterations = iterations
	result.polishIterations = polishUsed
	result.residual = residual
	result.heightConfidence = heightConfidenceFromResidual(residual)
	return result
end

-- ---------------------------------------------------------------------------
-- Introspection, copying, cloning
-- ---------------------------------------------------------------------------

local function copyConfig(cfg: OceanConfig): OceanConfig
	return {
		preset = cfg.preset,
		seed = cfg.seed,
		waveCount = cfg.waveCount,
		windDirection = cfg.windDirection,
		windSpeed = cfg.windSpeed,
		gamma = cfg.gamma,
		steepness = cfg.steepness,
		amplitudeScale = cfg.amplitudeScale,
		timeScale = cfg.timeScale,
		seaDepth = cfg.seaDepth,
		baseAmplitude = cfg.baseAmplitude,
		peakWavelength = cfg.peakWavelength,
		maxSteepness = cfg.maxSteepness,
		perWaveSteepnessCap = cfg.perWaveSteepnessCap,
		foamThreshold = cfg.foamThreshold,
		foamFalloff = cfg.foamFalloff,
		shoalTransition = cfg.shoalTransition,
		maxShoalGain = cfg.maxShoalGain,
		shoalSteepnessBoost = cfg.shoalSteepnessBoost,
		directionalSpreadPeak = cfg.directionalSpreadPeak,
		depthFunction = cfg.depthFunction,
		depthGrid = copyDepthGrid(cfg.depthGrid),
		foamMultiplier = cfg.foamMultiplier,
		maxAmplitude = cfg.maxAmplitude,
		minWavelength = cfg.minWavelength,
		maxWavelength = cfg.maxWavelength,
		actualSteepnessSum = cfg.actualSteepnessSum,
		groupCounts = { cfg.groupCounts[1], cfg.groupCounts[2], cfg.groupCounts[3] },
	}
end

local function copyWave(wave: WaveComponent): WaveComponent
	return {
		index = wave.index,
		group = wave.group,
		groupIndex = wave.groupIndex,
		slot = wave.slot,
		wavelength = wave.wavelength,
		wavenumber = wave.wavenumber,
		frequencyRatio = wave.frequencyRatio,
		amplitude = wave.amplitude,
		directionX = wave.directionX,
		directionZ = wave.directionZ,
		directionAngle = wave.directionAngle,
		directionOffset = wave.directionOffset,
		spreadS = wave.spreadS,
		phase = wave.phase,
		phaseCorrection = wave.phaseCorrection or 0,
		angularFrequency = wave.angularFrequency,
		period = wave.period,
		effectivePeriod = wave.effectivePeriod,
		groupSpeed = wave.groupSpeed,
		spectralWeight = wave.spectralWeight,
		Q = wave.Q,
		steepness = wave.steepness,
		packet = if wave.packet ~= nil then {
			key = wave.packet.key,
			s0 = wave.packet.s0,
			u0 = wave.packet.u0,
			groupSpeed = wave.packet.groupSpeed,
			sigmaAlong = wave.packet.sigmaAlong,
			sigmaCross = wave.packet.sigmaCross,
			wrapLength = wave.packet.wrapLength,
			referenceTime = wave.packet.referenceTime,
			modDepth = wave.packet.modDepth,
			modRate = wave.packet.modRate,
			modPhase = wave.packet.modPhase,
		} else nil,
		Class = wave.Class,
		classIndex = wave.classIndex,
		classWeight = wave.classWeight,
		classAmplitude = wave.classAmplitude,
		Key = wave.Key,
		Layer = wave.Layer,
		baseAmplitude = wave.baseAmplitude,
		escalationWeight = wave.escalationWeight,
	}
end

local function getConfig(waveSet: WaveSet): OceanConfig
	return copyConfig(waveSet.config)
end

local function listWaves(waveSet: WaveSet): { WaveComponent }
	local result: { WaveComponent } = {}
	for i = 1, #waveSet._waves do
		result[i] = copyWave(waveSet._waves[i])
	end
	return result
end

-- Input-field view of a resolved config (used by clone with overrides).
local function configToInput(cfg: OceanConfig): OceanConfigInput
	return {
		preset = cfg.preset,
		seed = cfg.seed,
		waveCount = cfg.waveCount,
		windDirection = cfg.windDirection,
		windSpeed = cfg.windSpeed,
		gamma = cfg.gamma,
		steepness = cfg.steepness,
		amplitudeScale = cfg.amplitudeScale,
		timeScale = cfg.timeScale,
		seaDepth = cfg.seaDepth,
		baseAmplitude = cfg.baseAmplitude,
		peakWavelength = cfg.peakWavelength,
		maxSteepness = cfg.maxSteepness,
		perWaveSteepnessCap = cfg.perWaveSteepnessCap,
		foamThreshold = cfg.foamThreshold,
		foamFalloff = cfg.foamFalloff,
		shoalTransition = cfg.shoalTransition,
		maxShoalGain = cfg.maxShoalGain,
		shoalSteepnessBoost = cfg.shoalSteepnessBoost,
		directionalSpreadPeak = cfg.directionalSpreadPeak,
		depthFunction = cfg.depthFunction,
		depthGrid = copyDepthGrid(cfg.depthGrid),
	}
end

local function overlayInput(base: OceanConfigInput, overrides: OceanConfigInput): OceanConfigInput
	if overrides.preset ~= nil then
		base.preset = overrides.preset
	end
	if overrides.seed ~= nil then
		base.seed = overrides.seed
	end
	if overrides.waveCount ~= nil then
		base.waveCount = overrides.waveCount
	end
	if overrides.windDirection ~= nil then
		base.windDirection = overrides.windDirection
	end
	if overrides.windSpeed ~= nil then
		base.windSpeed = overrides.windSpeed
	end
	if overrides.gamma ~= nil then
		base.gamma = overrides.gamma
	end
	if overrides.steepness ~= nil then
		base.steepness = overrides.steepness
	end
	if overrides.amplitudeScale ~= nil then
		base.amplitudeScale = overrides.amplitudeScale
	end
	if overrides.timeScale ~= nil then
		base.timeScale = overrides.timeScale
	end
	if overrides.seaDepth ~= nil then
		base.seaDepth = overrides.seaDepth
	end
	if overrides.baseAmplitude ~= nil then
		base.baseAmplitude = overrides.baseAmplitude
	end
	if overrides.peakWavelength ~= nil then
		base.peakWavelength = overrides.peakWavelength
	end
	if overrides.maxSteepness ~= nil then
		base.maxSteepness = overrides.maxSteepness
	end
	if overrides.perWaveSteepnessCap ~= nil then
		base.perWaveSteepnessCap = overrides.perWaveSteepnessCap
	end
	if overrides.foamThreshold ~= nil then
		base.foamThreshold = overrides.foamThreshold
	end
	if overrides.foamFalloff ~= nil then
		base.foamFalloff = overrides.foamFalloff
	end
	if overrides.shoalTransition ~= nil then
		base.shoalTransition = overrides.shoalTransition
	end
	if overrides.maxShoalGain ~= nil then
		base.maxShoalGain = overrides.maxShoalGain
	end
	if overrides.shoalSteepnessBoost ~= nil then
		base.shoalSteepnessBoost = overrides.shoalSteepnessBoost
	end
	if overrides.directionalSpreadPeak ~= nil then
		base.directionalSpreadPeak = overrides.directionalSpreadPeak
	end
	if overrides.depthFunction ~= nil then
		base.depthFunction = overrides.depthFunction
	end
	if overrides.depthGrid ~= nil then
		base.depthGrid = overrides.depthGrid
	end
	return base
end

-- Clone returns an independent wave set.  With overrides, the resolved config
-- is merged with overrides and rebuilt.  If overrides.preset names a different
-- preset, that preset's defaults are used and only fields present in overrides
-- are carried over (pass the fields to keep explicitly).
local function clone(waveSet: WaveSet, overrides: OceanConfigInput?): WaveSet
	if overrides ~= nil then
		local presetOverride: string? = overrides.preset
		if presetOverride ~= nil and string.lower(presetOverride) ~= waveSet.preset then
			return new(overrides)
		end
		local merged: OceanConfigInput = overlayInput(configToInput(waveSet.config), overrides)
		return new(merged)
	end
	local copiedConfig: OceanConfig = copyConfig(waveSet.config)
	local copiedWaves: { WaveComponent } = {}
	for i = 1, #waveSet._waves do
		copiedWaves[i] = copyWave(waveSet._waves[i])
	end
	return {
		preset = waveSet.preset,
		seed = waveSet.seed,
		waveCount = waveSet.waveCount,
		config = copiedConfig,
		maxAmplitude = waveSet.maxAmplitude,
		minWavelength = waveSet.minWavelength,
		maxWavelength = waveSet.maxWavelength,
		steepnessSum = waveSet.steepnessSum,
		spectrumHs = waveSet.spectrumHs,
		baseHs = waveSet.baseHs,
		totalAmplitude = waveSet.totalAmplitude,
		classCounts = if waveSet.classCounts ~= nil then table.clone(waveSet.classCounts) else nil,
		classWeights = if waveSet.classWeights ~= nil then table.clone(waveSet.classWeights) else nil,
		classAmplitudes = if waveSet.classAmplitudes ~= nil then table.clone(waveSet.classAmplitudes) else nil,
		_waves = copiedWaves,
	}
end

-- ---------------------------------------------------------------------------
-- Self test (for Studio command bar / diagnostics)
-- ---------------------------------------------------------------------------

local function rmsHeight(waveSet: WaveSet): number
	local sumSquares: number = 0.0
	for i = 1, #waveSet._waves do
		local amplitude: number = waveSet._waves[i].amplitude
		sumSquares += amplitude * amplitude
	end
	return math.sqrt(0.5 * sumSquares)
end

local function selfTest(): SelfTestResult
	local maxHeightError: number = 0.0
	local maxNormalError: number = 0.0
	local maxTangentError: number = 0.0
	local maxJacobianError: number = 0.0
	local minJacobian: number = math.huge
	local maxSteepnessSum: number = 0.0
	local normalOrientationOk: boolean = true
	local steepnessOk: boolean = true
	local foamRangeOk: boolean = true
	local foamSeen: boolean = false

	-- Flat zero-amplitude water must be exactly flat with identity basis.
	local flatOk: boolean = true
	local flatSet: WaveSet = createWaveSet("normal", { amplitudeScale = 0.0, steepness = 0.0, seed = 7 })
	local flatScratch: SurfaceSample = newSampleTable()
	local flatPoints: { { number } } = {
		{ -12.5, 7.3, 0.0 },
		{ 0.0, 0.0, 2.2 },
		{ 33.1, -18.4, 9.7 },
	}
	for i = 1, #flatPoints do
		local fx: number = flatPoints[i][1]
		local fz: number = flatPoints[i][2]
		local ft: number = flatPoints[i][3]
		sampleSurface(flatSet, fx, fz, ft, flatScratch)
		if
			math.abs(flatScratch.y) > 1.0e-7
			or (flatScratch.normal - Vector3.new(0.0, 1.0, 0.0)).Magnitude > 1.0e-7
			or math.abs(flatScratch.jacobian - 1.0) > 1.0e-7
			or flatScratch.foamSource ~= 0.0
			or math.abs(getHeight(flatSet, fx, fz, ft)) > 1.0e-7
		then
			flatOk = false
		end
	end

	local sets: { WaveSet } = {
		createWaveSet("calm"),
		createWaveSet("normal"),
		createWaveSet("stormy"),
	}

	for s = 1, #sets do
		local ws = sets[s]
		local total: number = 0.0
		for i = 1, #ws._waves do
			local wave = ws._waves[i]
			total += wave.steepness
			if wave.steepness > ws.config.perWaveSteepnessCap + 1.0e-9 then
				steepnessOk = false
			end
			if math.abs(wave.Q * wave.wavenumber * wave.amplitude - wave.steepness) > 1.0e-9 then
				steepnessOk = false
			end
		end
		if
			math.abs(total - ws.steepnessSum) > 1.0e-9
			or total > 1.0 + 1.0e-9
			or total > ws.config.maxSteepness + 1.0e-9
		then
			steepnessOk = false
		end
		if total > maxSteepnessSum then
			maxSteepnessSum = total
		end
	end

	local xs: { number } = { -31.7, 2.3, 17.9, 43.1 }
	local zs: { number } = { -24.2, 5.5, 29.8, 51.4 }
	local times: { number } = { 0.0, 1.7, 5.3 }
	local h: number = 1.0e-3
	local inv2h: number = 0.5 / h
	local refOpts: HeightOptions = { iterations = 16, polish = false }

	local base: SurfaceSample = newSampleTable()
	local pXp: SurfaceSample = newSampleTable()
	local pXm: SurfaceSample = newSampleTable()
	local pZp: SurfaceSample = newSampleTable()
	local pZm: SurfaceSample = newSampleTable()

	for s = 1, #sets do
		local ws = sets[s]
		for xi = 1, #xs do
			for zi = 1, #zs do
				for ti = 1, #times do
					local x: number = xs[xi]
					local z: number = zs[zi]
					local t: number = times[ti]

					sampleSurface(ws, x, z, t, base)
					if base.normal.Y <= 0.0 then
						normalOrientationOk = false
					end
					if base.jacobian <= 0.0 then
						minJacobian = math.min(minJacobian, base.jacobian)
					elseif base.jacobian < minJacobian then
						minJacobian = base.jacobian
					end
					if base.foamSource < 0.0 or base.foamSource > 1.0 then
						foamRangeOk = false
					end
					if base.foamSource > 0.0 then
						foamSeen = true
					end

					sampleSurface(ws, x + h, z, t, pXp)
					sampleSurface(ws, x - h, z, t, pXm)
					sampleSurface(ws, x, z + h, t, pZp)
					sampleSurface(ws, x, z - h, t, pZm)

					-- Scalar differences stay in double precision; Vector3 stores
					-- float32, whose ~1e-6 stud rounding would be amplified by 1/(2h)
					-- in a finite-difference derivative.  Convert to Vector3 only
					-- after differencing.
					local xxFd: number = (pXp.x - pXm.x) * inv2h
					local yxFd: number = (pXp.y - pXm.y) * inv2h
					local zxFd: number = (pXp.z - pXm.z) * inv2h
					local xzFd: number = (pZp.x - pZm.x) * inv2h
					local yzFd: number = (pZp.y - pZm.y) * inv2h
					local zzFd: number = (pZp.z - pZm.z) * inv2h
					local dPdx: Vector3 = Vector3.new(xxFd, yxFd, zxFd)
					local dPdz: Vector3 = Vector3.new(xzFd, yzFd, zzFd)
					local fdNormal: Vector3 = dPdz:Cross(dPdx).Unit
					local fdTangent: Vector3 = dPdx.Unit

					local normalError: number = (fdNormal - base.normal).Magnitude
					if normalError > maxNormalError then
						maxNormalError = normalError
					end
					local tangentError: number = (fdTangent - base.tangent).Magnitude
					if tangentError > maxTangentError then
						maxTangentError = tangentError
					end

					local fdJacobian: number = xxFd * zzFd - xzFd * zxFd
					local jacobianError: number = math.abs(base.jacobian - fdJacobian)
					if jacobianError > maxJacobianError then
						maxJacobianError = jacobianError
					end

					local yDefault: number = getHeight(ws, x, z, t)
					local yReference: number = getHeight(ws, x, z, t, refOpts)
					local heightError: number = math.abs(yDefault - yReference)
					if heightError > maxHeightError then
						maxHeightError = heightError
					end
				end
			end
		end
	end

	local calmRms: number = rmsHeight(sets[1])
	local normalRms: number = rmsHeight(sets[2])
	local stormyRms: number = rmsHeight(sets[3])

	local normalOk: boolean = normalOrientationOk
		and maxNormalError < 1.0e-4
		and maxTangentError < 1.0e-4
	local jacobianOk: boolean = minJacobian > 0.0 and maxJacobianError < 1.0e-4
	local heightOk: boolean = maxHeightError < 1.0e-3
	local rmsOk: boolean = calmRms < normalRms and normalRms < stormyRms

	local ok: boolean = flatOk
		and normalOk
		and jacobianOk
		and heightOk
		and steepnessOk
		and rmsOk
		and foamRangeOk

	return {
		ok = ok,
		maxHeightError = maxHeightError,
		maxNormalError = maxNormalError,
		maxTangentError = maxTangentError,
		maxJacobianError = maxJacobianError,
		minJacobian = minJacobian,
		maxSteepnessSum = maxSteepnessSum,
		calmRms = calmRms,
		normalRms = normalRms,
		stormyRms = stormyRms,
		flatOk = flatOk,
		normalOk = normalOk,
		jacobianOk = jacobianOk,
		heightOk = heightOk,
		steepnessOk = steepnessOk,
		rmsOk = rmsOk,
		foamRangeOk = foamRangeOk,
		foamSeen = foamSeen,
	}
end

-- ---------------------------------------------------------------------------
-- Module table
-- ---------------------------------------------------------------------------

local OceanWaves = {
	new = new,
	createWaveSet = createWaveSet,
	preset = createWaveSet,
	getConfig = getConfig,
	listWaves = listWaves,
	clone = clone,
	setDepthAt = setDepthAt,
	newSampleTable = newSampleTable,
	sampleSurface = sampleSurface,
	sampleInto = sampleInto,
	getHeight = getHeight,
	getNormal = getNormal,
	getFlow = getFlow,
	getSurfaceInfo = getSurfaceInfo,
	getSurfaceState = getSurfaceState,
	selfTest = selfTest,
}

return OceanWaves
