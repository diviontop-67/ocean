-- Pure Lune validation for WaveMath dispersion, finite-depth group speed,
-- nominal/effective periods and Analyze period metadata.
-- Run: lune run tests/test_wave_dispersion.luau

local PhysicsUnits = require("../src/shared/PhysicsUnits")
script = {}
local WaveMath = require("../src/shared/WaveMath")

local G = PhysicsUnits.GravityStudsPerSecond2
local TWO_PI = 2.0 * math.pi

local function isFinite(x)
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

local function assertFinite(x, label)
	assert(isFinite(x), tostring(label) .. ": not a finite number (" .. tostring(x) .. ")")
end

local function approx(a, b, tol, label)
	assertFinite(a, label or "value")
	assertFinite(b, (label or "approx") .. " (expected)")
	assert(math.abs(a - b) <= tol,
		string.format("%s: %.9f vs %.9f (tol %.3g)", label or "approx", a, b, tol))
end

local function relApprox(a, b, relTol, label)
	assertFinite(a, label or "value")
	local scale = math.max(math.abs(a), math.abs(b), 1.0e-12)
	assert(math.abs(a - b) <= relTol * scale,
		string.format("%s: %.9f vs %.9f (rel %.3g)", label or "approx", a, b, relTol))
end

-- ---------------------------------------------------------------------------
-- 1. Deep-water dispersion / phase speed / group speed
-- ---------------------------------------------------------------------------
local lambda = 200.0
local k200 = WaveMath.Wavenumber(lambda)
local omega200 = WaveMath.DeepWaterOmega(lambda)
approx(omega200, math.sqrt(G * k200), 1e-12, "deep omega = sqrt(g*k)")
approx(WaveMath.FiniteDepthOmega(k200, 1000.0), omega200, 1e-12, "deep FiniteDepthOmega")
local cp200 = omega200 / k200
approx(cp200, math.sqrt(G / k200), 1e-9, "deep phase speed omega/k = sqrt(g/k)")
local cgDeep = WaveMath.GroupSpeedFiniteDepth(omega200, k200, 1000.0)
approx(cgDeep, 0.5 * cp200, 1e-12, "deep finite-depth group speed = cp/2")
approx(WaveMath.GroupSpeedFiniteDepth(omega200, k200, nil), 0.5 * cp200, 1e-12, "nil depth -> deep group speed")
approx(WaveMath.GroupSpeedFiniteDepth(omega200, k200, 0.0), 0.5 * cp200, 1e-12, "zero depth -> deep group speed")
approx(WaveMath.GroupSpeedFiniteDepth(omega200, k200, 400.0), 0.5 * cp200, 1e-12, "2kh>20 -> deep group speed")
approx(WaveMath.GroupSpeedFiniteDepth(omega200, k200, 5000.0), 0.5 * cp200, 1e-12, "large depth -> deep group speed")
assertFinite(WaveMath.GroupSpeedFiniteDepth(10.0, 10.0, 100000.0), "no sinh overflow at huge kh")
approx(WaveMath.GroupSpeedFiniteDepth(10.0, 10.0, 100000.0), 0.5 * (10.0 / 10.0), 1e-12, "huge kh deep limit")

-- Deep-water Newton shortcut.
local kDeep200 = omega200 * omega200 / G
local kShort, shortIters = WaveMath.FiniteDepthWavenumber(omega200, 100000.0)
approx(kShort, kDeep200, 1e-12, "deep Newton shortcut k")
assert(shortIters == 0, "deep shortcut uses 0 iterations")
print("deep dispersion: OK")

-- ---------------------------------------------------------------------------
-- 2. Finite-depth phase / group speed and kh limits
-- ---------------------------------------------------------------------------
-- Compare group speed against d(omega)/dk by central difference.
local function numericGroupSpeed(k, depth)
	local dk = math.max(k * 1.0e-5, 1.0e-8)
	local wPlus = WaveMath.FiniteDepthOmega(k + dk, depth)
	local wMinus = WaveMath.FiniteDepthOmega(k - dk, depth)
	return (wPlus - wMinus) / (2.0 * dk)
end

for _, depth in ipairs({ 2.0, 5.0, 20.0, 150.0 }) do
	for _, k in ipairs({ 0.01, 0.08, 0.3 }) do
		local omega = WaveMath.FiniteDepthOmega(k, depth)
		local cp = omega / k
		local cg = WaveMath.GroupSpeedFiniteDepth(omega, k, depth)
		local numeric = numericGroupSpeed(k, depth)
		relApprox(cg, numeric, 1e-4, string.format("cg vs domega/dk h=%.1f k=%.3f", depth, k))
		assert(cg >= 0.5 * cp - 1e-9 and cg <= cp + 1e-9,
			string.format("cg outside [cp/2, cp] at h=%.1f k=%.3f: %.6f vs cp %.6f", depth, k, cg, cp))
	end
end

-- Shallow limit: kh -> 0, omega ~ k*sqrt(g*h), cg -> cp -> sqrt(g*h).
local shallowH = 4.0
local shallowC = math.sqrt(G * shallowH)
local prevRatio = 0.0
for _, kh in ipairs({ 0.2, 0.05, 0.01, 0.001 }) do
	local k = kh / shallowH
	local omega = WaveMath.FiniteDepthOmega(k, shallowH)
	local cp = omega / k
	local cg = WaveMath.GroupSpeedFiniteDepth(omega, k, shallowH)
	relApprox(cp, shallowC, 0.02, "shallow phase speed kh=" .. kh)
	relApprox(cg, cp, 0.02, "shallow group vs phase kh=" .. kh)
	assert(cg >= prevRatio * cp - 1e-12, "shallow cg/cp should approach 1 as kh shrinks")
	prevRatio = cg / cp
	local ratio = cg / cp
	assert(ratio <= 1.0 + 1e-9 and ratio >= 0.5 - 1e-9, "shallow ratio out of bounds")
end
-- Very small k takes the guarded shallow branch and stays finite.
local tinyK = 1.0e-12
local tinyOmega = tinyK * shallowC
local tinyCg = WaveMath.GroupSpeedFiniteDepth(tinyOmega, tinyK, shallowH)
assertFinite(tinyCg, "tiny k group speed")
relApprox(tinyCg, shallowC, 1e-6, "tiny k shallow group speed")
assertFinite(WaveMath.GroupSpeedFiniteDepth(tinyOmega, 0.0, shallowH), "zero k group speed")
assert(WaveMath.GroupSpeedFiniteDepth(tinyOmega, 0.0, shallowH) == 0.0, "zero k -> 0")

-- Monotone approach to the deep limit as depth grows.
local kFixed = 0.05
local omegaFixed = WaveMath.FiniteDepthOmega(kFixed, 10000.0)
assertFinite(WaveMath.GroupSpeedFiniteDepth(omegaFixed, kFixed, 100000.0), "deep monotonic finite")
print("finite-depth phase/group speed: OK")

-- ---------------------------------------------------------------------------
-- 3. Finite-depth dispersion + Newton convergence / monotonicity
-- ---------------------------------------------------------------------------
-- omega(k, h) is strictly increasing in k.
for _, depth in ipairs({ 1.0, 5.0, 40.0 }) do
	local prev = -1.0
	for _, k in ipairs({ 0.001, 0.01, 0.05, 0.2, 1.0, 4.0 }) do
		local omega = WaveMath.FiniteDepthOmega(k, depth)
		assertFinite(omega, "finite omega")
		assert(omega > prev, string.format("omega not increasing in k at h=%.1f k=%.3f", depth, k))
		prev = omega
	end
end

-- Newton solve: converged residual, bounded iterations, monotone in omega,
-- and shallower water needs larger k for the same omega.
local omegas = { 0.05, 0.2, 0.5, 1.0, 2.0, 4.0 }
for _, depth in ipairs({ 0.5, 1.0, 2.0, 5.0, 15.0, 40.0, 200.0 }) do
	local prevK = 0.0
	for _, omega in ipairs(omegas) do
		local k, iters = WaveMath.FiniteDepthWavenumber(omega, depth)
		assertFinite(k, string.format("Newton k h=%.1f w=%.2f", depth, omega))
		assert(k > 0, "Newton k must be positive")
		local kDeep = omega * omega / G
		if kDeep * depth >= 20.0 then
			assert(iters == 0, "deep-water shortcut should use 0 iterations")
		else
			assert(iters >= 1 and iters <= 8, "Newton iterations out of range: " .. tostring(iters))
		end
		local residual = WaveMath.FiniteDepthOmega(k, depth)
		relApprox(residual, omega, 1e-6, string.format("Newton residual h=%.1f w=%.2f", depth, omega))
		assert(k > prevK, string.format("Newton k not monotone in omega h=%.1f", depth))
		if depth >= 2.0 then
			assert(k >= kDeep - 1e-9, "finite-depth k must be >= deep k")
			local kDeeper = WaveMath.FiniteDepthWavenumber(omega, depth * 10.0)
			assert(k >= kDeeper - 1e-9, string.format("k should decrease as depth increases h=%.1f w=%.2f: k=%.9f kDeeper=%.9f", depth, omega, k, kDeeper))
		end
		prevK = k
	end
end
-- Shallow-water solve: omega = k*sqrt(g*h) with tiny correction.
local shallowDepth = 3.0
local shallowOmega = 0.3
local kSh, itSh = WaveMath.FiniteDepthWavenumber(shallowOmega, shallowDepth)
assert(itSh <= 8 and kSh > 0 and isFinite(kSh), "shallow Newton")
approx(kSh, shallowOmega / math.sqrt(G * shallowDepth), shallowOmega / math.sqrt(G * shallowDepth) * 0.02, "shallow Newton k")
print("Newton convergence/monotonicity: OK")

-- ---------------------------------------------------------------------------
-- 4. Nominal vs effective period
-- ---------------------------------------------------------------------------
local omega = 1.25
local nominal = WaveMath.NominalPeriod(omega)
approx(nominal, TWO_PI / omega, 1e-12, "NominalPeriod")
approx(WaveMath.EffectiveOmega(omega, 1.12), omega * 1.12, 1e-12, "EffectiveOmega timeScale=1.12")
approx(WaveMath.EffectivePeriod(omega, 1.12), nominal / 1.12, 1e-12, "EffectivePeriod timeScale=1.12")
approx(WaveMath.EffectiveOmega(omega), omega, 1e-12, "EffectiveOmega nil timeScale")
approx(WaveMath.EffectivePeriod(omega), nominal, 1e-12, "EffectivePeriod nil timeScale")
approx(WaveMath.EffectivePeriod(omega, 0.5), nominal * 2.0, 1e-12, "EffectivePeriod timeScale=0.5")

-- Invalid inputs are guarded (no NaN/inf).
for _, badScale in ipairs({ 0.0, -1.5, 0.0 / 0.0, math.huge }) do
	approx(WaveMath.EffectiveOmega(omega, badScale), omega, 1e-12, "bad timeScale fallback omega")
	approx(WaveMath.EffectivePeriod(omega, badScale), nominal, 1e-12, "bad timeScale fallback period")
end
for _, badOmega in ipairs({ 0.0, -2.0, 0.0 / 0.0, math.huge }) do
	assert(WaveMath.NominalPeriod(badOmega) == 0.0, "invalid omega nominal period")
	assert(WaveMath.EffectiveOmega(badOmega, 1.12) == 0.0, "invalid omega effective omega")
	assert(WaveMath.EffectivePeriod(badOmega, 1.12) == 0.0, "invalid omega effective period")
end
-- Guarded invalid inputs for group speed.
for _, args in ipairs({
	{ 0.0, 0.1, 5.0 },
	{ 0.0 / 0.0, 0.1, 5.0 },
	{ 1.0, 0.0, 5.0 },
	{ 1.0, 0.1, 0.0 / 0.0 },
	{ 1.0, 0.1, -3.0 },
}) do
	local cg = WaveMath.GroupSpeedFiniteDepth(args[1], args[2], args[3])
	assertFinite(cg, "guarded GroupSpeedFiniteDepth")
end
print("nominal/effective periods: OK")

-- ---------------------------------------------------------------------------
-- 5. Analyze: existing fields preserved + Dominant/component period metadata
-- ---------------------------------------------------------------------------
local function makeWave(key, layer, wavelength, amplitude, steepness)
	local k = WaveMath.Wavenumber(wavelength)
	local w = math.sqrt(G * k)
	return {
		Key = key,
		Layer = layer,
		Class = layer,
		wavelength = wavelength,
		wavenumber = k,
		angularFrequency = w,
		amplitude = amplitude,
		steepness = steepness,
		Q = 0.5,
	}
end

local waves = {
	makeWave("longA", "LongSwell", 220.0, 2.5, 0.30),
	makeWave("windA", "WindSea", 40.0, 1.0, 0.20),
	makeWave("chopA", "ShortChop", 8.0, 0.4, 0.10),
}
local timeScale = 1.12
local waveSet = {
	_waves = waves,
	config = { timeScale = timeScale },
	spectrumCfg = { PeakWavelength = 180.0 },
}
local analysis = WaveMath.Analyze(waveSet)
local expectedVariance = 0.5 * (2.5 * 2.5 + 1.0 * 1.0 + 0.4 * 0.4)
local expectedDominantPeriod = PhysicsUnits.DeepWaterPeriod(220.0)
approx(analysis.ComponentCount, 3, 0, "Analyze ComponentCount")
approx(analysis.DominantWavelength, 220.0, 0, "Analyze DominantWavelength")
approx(analysis.DominantPeriod, expectedDominantPeriod, 1e-9, "Analyze DominantPeriod")
approx(analysis.PeakPeriod, PhysicsUnits.DeepWaterPeriod(180.0), 1e-9, "Analyze PeakPeriod")
approx(analysis.TotalVariance, expectedVariance, 1e-12, "Analyze TotalVariance")
approx(analysis.Hs, 4.0 * math.sqrt(expectedVariance), 1e-9, "Analyze Hs")
approx(analysis.Budget, 0.60, 1e-12, "Analyze Budget")

assert(analysis.Dominant ~= nil, "Analyze.Dominant missing")
local dom = analysis.Dominant
assert(dom.Key == "longA" and dom.Layer == "LongSwell", "Analyze.Dominant identity")
approx(dom.Wavelength, 220.0, 0, "Dominant.Wavelength")
approx(dom.Amplitude, 2.5, 0, "Dominant.Amplitude")
approx(dom.K, WaveMath.Wavenumber(220.0), 1e-12, "Dominant.K")
approx(dom.Omega, waves[1].angularFrequency, 1e-12, "Dominant.Omega")
approx(dom.Period, analysis.DominantPeriod, 1e-12, "Dominant.Period")
approx(dom.NominalPeriod, TWO_PI / waves[1].angularFrequency, 1e-12, "Dominant.NominalPeriod")
approx(dom.EffectivePeriod, dom.NominalPeriod / timeScale, 1e-12, "Dominant.EffectivePeriod")
assert(dom.EffectivePeriod < dom.NominalPeriod, "faster timeScale shortens effective period")

for i = 1, #analysis.Components do
	local c = analysis.Components[i]
	local w = waves[i]
	assert(c.Key == w.Key and c.Layer == w.Layer and c.Class == w.Class, "component metadata preserved")
	approx(c.Wavelength, w.wavelength, 0, "component Wavelength")
	approx(c.Amplitude, w.amplitude, 0, "component Amplitude")
	approx(c.Omega, w.angularFrequency, 1e-12, "component Omega")
	approx(c.K, w.wavenumber, 1e-12, "component K")
	approx(c.Q, w.Q, 0, "component Q")
	approx(c.Steepness, w.steepness, 0, "component Steepness")
	approx(c.Variance, 0.5 * w.amplitude * w.amplitude, 1e-12, "component Variance")
	approx(c.Period, TWO_PI / w.angularFrequency, 1e-12, "component Period preserved")
	approx(c.NominalPeriod, TWO_PI / w.angularFrequency, 1e-12, "component NominalPeriod")
	approx(c.EffectivePeriod, c.NominalPeriod / timeScale, 1e-12, "component EffectivePeriod")
	assertFinite(c.NominalPeriod, "component NominalPeriod finite")
	assertFinite(c.EffectivePeriod, "component EffectivePeriod finite")
	assert(c.EffectivePeriod < c.NominalPeriod, "component effective period should shrink")
end

-- No timeScale present (or invalid): effective == nominal.
for _, cfg in ipairs({ {}, { timeScale = 0.0 }, { timeScale = 0.0 / 0.0 }, nil }) do
	local ws = {
		_waves = waves,
		config = cfg,
	}
	local a = WaveMath.Analyze(ws)
	assertFinite(a.Dominant.NominalPeriod, "default Dominant.NominalPeriod")
	assertFinite(a.Dominant.EffectivePeriod, "default Dominant.EffectivePeriod")
	approx(a.Dominant.EffectivePeriod, a.Dominant.NominalPeriod, 1e-12, "default effective == nominal")
	for i = 1, #a.Components do
		local c = a.Components[i]
		assertFinite(c.NominalPeriod, "default component NominalPeriod")
		assertFinite(c.EffectivePeriod, "default component EffectivePeriod")
		approx(c.EffectivePeriod, c.NominalPeriod, 1e-12, "default component effective == nominal")
	end
end

-- Nil waveSet keeps legacy zeros and finite Dominant metadata.
local nilAnalysis = WaveMath.Analyze(nil)
assert(nilAnalysis.DominantWavelength == 0 and nilAnalysis.DominantPeriod == 0, "nil Analyze legacy fields")
assert(nilAnalysis.Dominant ~= nil, "nil Analyze Dominant table")
for _, field in ipairs({ "Wavelength", "Amplitude", "Omega", "K", "Period", "NominalPeriod", "EffectivePeriod" }) do
	assert(nilAnalysis.Dominant[field] == 0, "nil Analyze Dominant." .. field)
end
assertFinite(nilAnalysis.Dominant.NominalPeriod, "nil Dominant.NominalPeriod")
assertFinite(nilAnalysis.Dominant.EffectivePeriod, "nil Dominant.EffectivePeriod")
print("Analyze period metadata: OK")

print("test_wave_dispersion: ALL PASS")
