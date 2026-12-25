-- Pure Lune validation focused on glitter/highlight behaviour:
--   * Fresnel grazing sparkle vs normal incidence
--   * roughness-controlled lobe width across the half vector
--   * light intensity scaling/capping and backlight rejection
--   * temporal smoothHighlight anti-flicker response
-- Run: lune run tests/test_ocean_glitter_math.luau

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
CFrame = roblox.CFrame
Vector2 = roblox.Vector2
Color3 = roblox.Color3

local Optics = require("../src/shared/OceanOpticsMath")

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
local function unit(v)
	return v / v.Magnitude
end
local function finiteVec(v)
	return typeof(v) == "Vector3" and finite(v.X) and finite(v.Y) and finite(v.Z)
end

local n = Vector3.new(0, 1, 0)
local view = unit(Vector3.new(0.45, 1, 0.15))
local light = unit(Vector3.new(-0.12, 0.86, 0.5))
local halfway = Optics.halfVector(view, light)

-- Fresnel & reflection foundations used by glints ---------------------------
check(Optics.fresnelSchlick(n:Dot(view)) > Optics.F0, "glancing view Fresnel above F0")
check(Optics.fresnelSchlick(1) < 0.021, "near-normal water reflectance stays low")
check(Optics.fresnelSchlick(0) == 1, "grazing reflectance reaches 1")
check(near(Optics.F0, 0.020373, 1e-5), "F0 calibrated for water/air")
local reflected = Optics.reflectDirection(Vector3.new(0, -1, 0), n)
check(reflected.Y > 0.999, "mirror reflection flips vertical incident")
check(finiteVec(Optics.reflectDirection(Vector3.new(0 / 0, 1, 0), n)), "NaN incident reflection finite")

-- Glitter lobe width across roughness ---------------------------------------
local roughnessSamples = { 0.08, 0.2, 0.45, 0.7, 0.95 }
local lobesAtHalf = {}
for _, roughness in ipairs(roughnessSamples) do
	local lobe = Optics.specularLobe(n, view, light, roughness)
	check(finite(lobe) and lobe >= 0 and lobe <= 1, "lobe bounded roughness=" .. tostring(roughness))
	lobesAtHalf[roughness] = lobe
end
check(lobesAtHalf[0.45] >= lobesAtHalf[0.08], "rougher surface has >= lobe off peak")
check(lobesAtHalf[0.7] >= lobesAtHalf[0.45], "lobe broadens monotonically with roughness")

-- At exact mirror alignment all roughness values peak.
check(near(Optics.specularLobe(n, n, n, 0.08), 1), "smooth aligned lobe 1")
check(near(Optics.specularLobe(n, n, n, 0.95), 1), "rough aligned lobe 1")

-- Half-vector variation: moving slightly off the reflection direction drops a
-- sharp lobe much faster than a broad one.
local alignedNormal = halfway
local perturbedNormal = unit(alignedNormal + Vector3.new(0.12, 0, 0.04))
local sharpAligned = Optics.specularLobe(alignedNormal, view, light, 0.1)
local sharpPerturbed = Optics.specularLobe(perturbedNormal, view, light, 0.1)
local broadPerturbed = Optics.specularLobe(perturbedNormal, view, light, 0.85)
check(sharpAligned > 0.85, "aligned sharp lobe peaks")
check(broadPerturbed > sharpPerturbed, "small normal perturbation retains rough highlight")
check(sharpPerturbed < sharpAligned * 0.75, "sharp lobe drops off-axis")
check(finite(Optics.glitterWeight(perturbedNormal, view, light, 0.1, 1)), "perturbed-normal glitter finite")

-- Glitter weight response to intensity and angle -----------------------------
local base = Optics.glitterWeight(n, view, light, 0.35, 1.0)
check(finite(base) and base > 0 and base <= 1, "base glitter weight in (0, 1]")
check(near(Optics.glitterWeight(n, view, light, 0.35, 0.5), base * 0.5, 1e-6), "half intensity halves weight")
check(Optics.glitterWeight(n, view, light, 0.35, 2.5) > base, "higher intensity raises weight")
check(Optics.glitterWeight(n, view, light, 0.35, 4.0) <= 1, "intensity cap keeps weight <= 1")
check(Optics.glitterWeight(alignedNormal, view, light, 0.35, 50) == 1, "extreme intensity clamps to 1")
check(Optics.glitterWeight(n, view, light, 0.35, 0) == 0, "zero intensity zero weight")
check(Optics.glitterWeight(n, view, light, 0.35, -3) == 0, "negative intensity zero weight")
check(Optics.glitterWeight(n, view, light, 0.35, 0 / 0) == 0, "NaN intensity zero weight")
check(Optics.glitterWeight(n, view, light, 0 / 0, 1) >= 0, "NaN roughness finite weight")
check(Optics.glitterWeight(n, view, light, -4, 1) >= 0, "negative roughness clamped")
check(Optics.glitterWeight(n, view, light, 8, 1) >= 0, "large roughness clamped")
check(Optics.glitterWeight(n, view, Vector3.new(0, -1, 0), 0.35, 1) == 0, "under-surface light zero weight")
check(Optics.glitterWeight(n, view, Vector3.new(1, 0, 0), 0.35, 1) == 0, "horizon light no peak")
check(Optics.glitterWeight(n, Vector3.new(0, -1, 0), light, 0.35, 1) == 0, "underwater view zero weight")

-- Glitter variation across a row of normal perturbations: all values finite,
-- bounded, and a rough surface varies less sharply than a smooth surface.
local perturbDirs = {
	unit(Vector3.new(0, 1, 0)),
	unit(Vector3.new(0.05, 1, 0)),
	unit(Vector3.new(-0.05, 1, 0.04)),
	unit(Vector3.new(0.12, 1, -0.06)),
	unit(Vector3.new(-0.16, 1, -0.02)),
	unit(Vector3.new(0.25, 1, 0.1)),
}
local function sampleRange(roughness)
	local minValue, maxValue = math.huge, -math.huge
	for _, perturb in ipairs(perturbDirs) do
		local w = Optics.glitterWeight(perturb, view, light, roughness, 1.4)
		check(finite(w) and w >= 0 and w <= 1, "perturbation glitter bounded")
		if w < minValue then
			minValue = w
		end
		if w > maxValue then
			maxValue = w
		end
	end
	return maxValue - minValue
end
local smoothRange = sampleRange(0.12)
local roughRange = sampleRange(0.9)
check(finite(smoothRange) and finite(roughRange), "perturbation ranges finite")
check(roughRange > smoothRange, "rough surface spreads glitter across normals")

-- Determinism -----------------------------------------------------------------
for _ = 1, 3 do
	check(Optics.glitterWeight(n, view, light, 0.4, 1.25) == Optics.glitterWeight(n, view, light, 0.4, 1.25), "glitter deterministic")
end

-- smoothHighlight anti-flicker -----------------------------------------------
-- Simulate an alternating highlight spike and check the filtered signal is
-- smoother (smaller total variation) than the raw signal.
local raw = {}
local filtered = {}
local previous = 0.1
for frame = 1, 120 do
	local value = if frame % 2 == 0 then 0.85 else 0.15
	raw[frame] = value
	previous = Optics.smoothHighlight(previous, value, 1 / 60, 0.18)
	filtered[frame] = previous
	check(finite(previous) and previous >= 0 and previous <= 1, "filtered highlight finite/bounded")
end
local rawVariation, filteredVariation = 0, 0
for frame = 2, #raw do
	rawVariation += math.abs(raw[frame] - raw[frame - 1])
	filteredVariation += math.abs(filtered[frame] - filtered[frame - 1])
end
check(filteredVariation < rawVariation * 0.35, "temporal filter removes most flicker")
check(filtered[120] < 0.85 and filtered[120] > 0.15, "filtered value stays between alternating extremes")
check(filtered[120] < filtered[119] == (raw[120] < raw[119]), "filter direction follows raw")
check(Optics.smoothHighlight(filtered[120], 0.85, 0, 0.18) == filtered[120], "anti-flicker holds on zero dt")

-- Sustained highlight converges without overshoot.
local held = 0.0
for _ = 1, 600 do
	held = Optics.smoothHighlight(held, 0.75, 1 / 60, 0.2)
end
check(held > 0.749 and held <= 0.75, "sustained highlight converges without overshoot")

-- Shorter response converges faster.
local slow, fast = 0.0, 0.0
for _ = 1, 20 do
	slow = Optics.smoothHighlight(slow, 1.0, 1 / 60, 0.6)
	fast = Optics.smoothHighlight(fast, 1.0, 1 / 60, 0.05)
end
check(fast > slow, "smaller response reacts faster")

-- Vector3 colour highlight filtering.
local colorPrev = Vector3.new(0.2, 0.3, 0.4)
local colorCur = Vector3.new(0.9, 0.7, 0.8)
local colorOut = Optics.smoothHighlight(colorPrev, colorCur, 1 / 30, 0.1)
check(finiteVec(colorOut), "Vector3 highlight finite")
check(colorOut.X > colorPrev.X and colorOut.X < colorCur.X, "Vector3 highlight moves toward current")
check(Optics.smoothHighlight(colorPrev, colorCur, 1 / 30, 0) == colorCur, "Vector3 zero response snaps")
check(Optics.smoothHighlight(colorPrev, colorCur, 0, 0.1) == colorPrev, "Vector3 zero dt holds")
check(Optics.smoothHighlight(colorPrev, Vector3.new(0 / 0, 0 / 0, 0 / 0), 0.1, 0.1) == colorPrev, "Vector3 invalid current holds")

print(string.format("test_ocean_glitter_math: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("test_ocean_glitter_math failed: %d", failed))
end
