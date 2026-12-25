-- Pure Lune validation for OceanVisualSampling (LOD geometry weights, rings,
-- fades and gate-plane transition helpers).
-- Run: lune run tests/test_ocean_visual_sampling.luau

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
CFrame = roblox.CFrame
Color3 = roblox.Color3

local Sampling = require("../src/shared/OceanVisualSampling")

local passed = 0
local failed = 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end
local function finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end
local function near(a, b, eps)
	return finite(a) and finite(b) and math.abs(a - b) <= (eps or 1e-6)
end

-- smooth01 -------------------------------------------------------------------
check(Sampling.smooth01(0) == 0, "smooth01(0) == 0")
check(Sampling.smooth01(1) == 1, "smooth01(1) == 1")
check(Sampling.smooth01(-5) == 0, "smooth01 clamps below 0")
check(Sampling.smooth01(5) == 1, "smooth01 clamps above 1")
check(near(Sampling.smooth01(0.5), 0.5), "smooth01(0.5) == 0.5")
check(Sampling.smooth01(0.25) < Sampling.smooth01(0.75), "smooth01 monotonic")
check(Sampling.smooth01(0 / 0) == 0, "smooth01 NaN -> 0")
check(Sampling.smooth01(math.huge) == 1, "smooth01 +inf -> 1")

-- smoothstep -----------------------------------------------------------------
check(Sampling.smoothstep(0, 1, -1) == 0, "smoothstep below edge -> 0")
check(Sampling.smoothstep(0, 1, 2) == 1, "smoothstep above edge -> 1")
check(near(Sampling.smoothstep(0, 1, 0.5), 0.5), "smoothstep midpoint")
check(near(Sampling.smoothstep(0, 10, 5), 0.5), "smoothstep scaled edges")
check(near(Sampling.smoothstep(10, 0, 5), 0.5), "smoothstep reversed edges")
check(Sampling.smoothstep(3, 3, 2.9) == 0, "smoothstep degenerate below -> 0")
check(Sampling.smoothstep(3, 3, 3.0) == 1, "smoothstep degenerate at/above -> 1")
check(Sampling.smoothstep(0, 1, 0 / 0) == 0, "smoothstep NaN value -> 0")

-- geometryWeight defaults 4/6 -------------------------------------------------
check(Sampling.DEFAULT_MIN_SAMPLES == 4, "default minSamples is 4")
check(Sampling.DEFAULT_FULL_SAMPLES == 6, "default fullSamples is 6")
check(Sampling.geometryWeight(30, 10) == 0, "3 samples per wavelength -> weight 0")
check(Sampling.geometryWeight(39.9, 10) == 0, "3.99 samples -> weight 0")
check(Sampling.geometryWeight(40, 10) == 0, "4 samples -> weight 0")
check(near(Sampling.geometryWeight(50, 10), 0.5), "5 samples -> weight 0.5")
check(Sampling.geometryWeight(60, 10) == 1, "6 samples -> weight 1")
check(Sampling.geometryWeight(200, 10) == 1, "over-sampled wave -> weight 1")
check(
	Sampling.geometryWeight(42, 10) < Sampling.geometryWeight(48, 10)
		and Sampling.geometryWeight(48, 10) < Sampling.geometryWeight(58, 10),
	"geometryWeight monotonic in sample count"
)
check(Sampling.geometryWeight(100, 10, 6, 10) == 1, "custom min/full respects fullSamples 10")
check(near(Sampling.geometryWeight(80, 10, 6, 10), 0.5), "8 samples at custom 6..10 midpoint")
check(Sampling.geometryWeight(60, 10, 6, 10) == 0, "6 samples at custom min -> 0")

-- custom 5/10 midpoint = 7.5 samples
check(near(Sampling.geometryWeight(75, 10, 5, 10), 0.5), "7.5 samples at custom 5..10 midpoint")
check(Sampling.geometryWeight(50, 10, 5, 10) == 0, "5 samples at custom min -> 0")
check(Sampling.geometryWeight(100, 10, 5, 10) == 1, "10 samples at custom full -> 1")

-- geometryWeight guards ------------------------------------------------------
check(Sampling.geometryWeight(0, 10) == 0, "zero wavelength -> 0")
check(Sampling.geometryWeight(-20, 10) == 0, "negative wavelength -> 0")
check(Sampling.geometryWeight(0 / 0, 10) == 0, "NaN wavelength -> 0")
check(Sampling.geometryWeight(100, 0) == 1, "zero grid spacing -> 1 (infinitely fine)")
check(Sampling.geometryWeight(100, -3) == 1, "negative grid spacing -> 1")
check(Sampling.geometryWeight(100, 0 / 0) == 0, "NaN grid spacing -> 0")
check(Sampling.geometryWeight(math.huge, 10) == 1, "+inf wavelength -> 1")
check(finite(Sampling.geometryWeight(55, 10, 0 / 0, math.huge)), "invalid sample limits remain finite")
check(Sampling.geometryWeight(100, 10, 10, 4) >= 0 and Sampling.geometryWeight(100, 10, 10, 4) <= 1, "inverted limits bounded")

-- weightedAmplitude ----------------------------------------------------------
check(near(Sampling.weightedAmplitude(2, 50, 10), 1), "weightedAmplitude at 0.5 weight")
check(Sampling.weightedAmplitude(2, 60, 10) == 2, "weightedAmplitude full resolution")
check(Sampling.weightedAmplitude(2, 30, 10) == 0, "weightedAmplitude undersampled -> 0")
check(Sampling.weightedAmplitude(-2, 50, 10) == 1, "negative base amplitude uses magnitude")
check(Sampling.weightedAmplitude(0, 60, 10) == 0, "zero base amplitude -> 0")
check(Sampling.weightedAmplitude(0 / 0, 60, 10) == 0, "NaN base amplitude -> 0")
check(Sampling.weightedAmplitude(2, 0 / 0, 10) == 0, "NaN wavelength -> 0 amplitude")

-- ringSpacing ----------------------------------------------------------------
check(near(Sampling.ringSpacing(7.5), 7.5), "numeric ring spacing")
check(Sampling.ringSpacing(0) == 0, "zero numeric spacing -> 0")
check(Sampling.ringSpacing(-4) == 0, "negative numeric spacing -> 0")
check(near(Sampling.ringSpacing({ Spacing = 7.5 }), 7.5), "Spacing field")
check(near(Sampling.ringSpacing({ GridSpacing = 3 }), 3), "GridSpacing field")
check(near(Sampling.ringSpacing({ Size = 300, Cells = 40 }), 7.5), "Size/Cells LOD shape")
check(near(Sampling.ringSpacing({ radius = 100, segments = 64 }), (2 * math.pi * 100) / 64), "Radius/Segments")
check(near(Sampling.ringSpacing({ Radius = 100, AngularStep = 0.1 }), 10), "Radius/AngularStep")
check(near(Sampling.ringSpacing({ Circumference = 600, Segments = 100 }), 6), "Circumference/Segments")
check(Sampling.ringSpacing(nil) == 0, "nil ring -> 0")
check(Sampling.ringSpacing({}) == 0, "empty ring -> 0")
check(Sampling.ringSpacing({ Spacing = 0 / 0, Radius = 10, Segments = 10 }) > 0, "invalid spacing falls through to radius")
check(Sampling.ringSpacing({ Size = 0, Cells = 10 }) == 0, "degenerate size -> 0")
check(Sampling.ringSpacing({ Radius = 10, Segments = 0 }) == 0, "degenerate segments -> 0")

-- ringWeight / ringWaveWeight ------------------------------------------------
local ring = { Radius = 100, Segments = 64 } -- spacing ~= 9.817
local spacing = Sampling.ringSpacing(ring)
check(near(Sampling.ringWeight(spacing * 5, ring, 4, 6), 0.5), "ringWeight midpoint at 5 samples")
check(Sampling.ringWeight(spacing * 3, ring) == 0, "ringWeight undersampled -> 0")
check(Sampling.ringWeight(spacing * 6, ring) == 1, "ringWeight fully sampled -> 1")
check(Sampling.ringWeight(100, nil) == 0, "invalid ring weight -> 0")
check(near(Sampling.ringWaveWeight({ wavelength = spacing * 6, amplitude = 2 }, ring), 2), "ringWaveWeight OceanWaves naming")
check(
	near(Sampling.ringWaveWeight({ Wavelength = spacing * 5, BaseAmplitude = 3 }, ring), 1.5),
	"ringWaveWeight config naming at midpoint"
)
check(near(Sampling.ringWaveWeight({ wavelength = spacing * 6 }, ring), 1), "ringWaveWeight missing amplitude defaults to 1")
check(Sampling.ringWaveWeight(nil, ring) == 0, "nil component -> 0")
check(Sampling.ringWaveWeight({ amplitude = 2 }, ring) == 0, "missing wavelength -> 0")
check(Sampling.ringWaveWeight({ wavelength = 60, amplitude = 2 }, nil) == 0, "invalid ring -> 0")
check(Sampling.ringWaveWeight({ wavelength = spacing * 3, amplitude = 2 }, ring) == 0, "undersampled component -> 0")

-- edgeFade / fadeIn / fadeOut ------------------------------------------------
check(Sampling.edgeFade(-1, 0, 20) == 0, "edgeFade before start -> 0")
check(near(Sampling.edgeFade(10, 0, 20), 0.5), "edgeFade midpoint -> 0.5")
check(Sampling.edgeFade(20, 0, 20) == 1, "edgeFade at end -> 1")
check(near(Sampling.edgeFade(10), 0.5), "edgeFade defaults 0..20")
check(Sampling.edgeFade(5, 10, 20) == 0, "edgeFade custom start")
check(near(Sampling.edgeFade(20, 10, 20), 0.5), "edgeFade custom start midpoint")
check(Sampling.edgeFade(0, 0, 0) == 1, "edgeFade zero length step at start")
check(Sampling.edgeFade(-0.1, 0, 0) == 0, "edgeFade zero length before start")
check(Sampling.edgeFade(0 / 0) == 0, "edgeFade NaN distance -> 0")
check(near(Sampling.edgeFade(10, 0 / 0, 20), 0.5), "edgeFade NaN start falls back to 0")
check(near(Sampling.fadeIn(0, 10, 5), 0.5), "fadeIn midpoint")
check(near(Sampling.fadeOut(0, 10, 5), 0.5), "fadeOut midpoint")
check(near(Sampling.fadeIn(0, 10, 3) + Sampling.fadeOut(0, 10, 3), 1), "fadeIn + fadeOut == 1")

-- planeBlend ----------------------------------------------------------------
local up = Vector3.new(0, 1, 0)
local origin = Vector3.new(0, 0, 0)
check(Sampling.planeBlend(Vector3.new(0, -2, 4), origin, up) == 0, "planeBlend behind plane -> 0")
check(near(Sampling.planeBlend(Vector3.new(5, 10, -7), origin, up), 0.5), "planeBlend default 20-stud band midpoint")
check(Sampling.planeBlend(Vector3.new(0, 35, 0), origin, up) == 1, "planeBlend beyond band -> 1")
check(near(Sampling.planeBlend(Vector3.new(0, 10, 0), origin, up * 4), 0.5), "planeBlend normalizes non-unit normal")
check(near(Sampling.planeBlend(Vector3.new(0, 15, 0), origin, up, 5, 20), 0.5), "planeBlend custom start offset")
check(Sampling.planeBlend(Vector3.new(0, 10, 0), origin, Vector3.new(0, 0, 0)) == 0, "planeBlend zero normal -> 0")
check(Sampling.planeBlend(Vector3.new(0 / 0, 0, 0), origin, up) == 0, "planeBlend NaN position -> 0")
check(Sampling.planeBlend(Vector3.new(0, 10, 0), origin, Vector3.new(0, 0 / 0, 0)) == 0, "planeBlend NaN normal -> 0")
check(Sampling.planeBlend(nil, origin, up) == 0, "planeBlend nil position -> 0")
check(Sampling.clamp01(5) == 1 and Sampling.clamp01(-5) == 0 and Sampling.clamp01(0 / 0) == 0, "clamp01 guards")

print(string.format("test_ocean_visual_sampling: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("test_ocean_visual_sampling failed: %d", failed))
end
