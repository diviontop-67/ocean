-- Pure Lune validation for the storm lightning frequency multiplier slice.
-- Exercises the exact pure helpers in src/server/StormLightningServer.luau
-- (extracted between LIGHTNING_GAP_PURE markers) plus static guards that the
-- cluster cadence and global broadcast rate caps remain untouched.
-- Run: lune run tests/test_lightning_multiplier.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Data = require("../src/shared/StormLightningData")

local function readServerSource()
	local candidates = {
		"src/server/StormLightningServer.luau",
		"../src/server/StormLightningServer.luau",
	}
	for _, path in ipairs(candidates) do
		local ok, isFile = pcall(function()
			return fs.isFile(path)
		end)
		if ok and isFile then
			return fs.readFile(path)
		end
	end
	error("could not locate src/server/StormLightningServer.luau")
end

local source = readServerSource()

local BEGIN_MARKER = "-- [LIGHTNING_GAP_PURE_BEGIN]"
local END_MARKER = "-- [LIGHTNING_GAP_PURE_END]"
local beginIndex = string.find(source, BEGIN_MARKER, 1, true)
assert(beginIndex ~= nil, "missing LIGHTNING_GAP_PURE_BEGIN marker")
local endIndex = string.find(source, END_MARKER, 1, true)
assert(endIndex ~= nil and endIndex > beginIndex, "missing LIGHTNING_GAP_PURE_END marker")

local pureBlock = string.sub(source, beginIndex + #BEGIN_MARKER, endIndex - 1)
local okLoad, chunk = pcall(luau.load, pureBlock .. "\nreturn StormLightningGap", {
	environment = { math = math, type = type },
})
assert(okLoad and type(chunk) == "function", "pure gap helper failed to compile: " .. tostring(chunk))
local Gap = chunk()

local function approx(actual, expected, eps, label)
	assert(type(actual) == "number" and actual == actual, label .. ": non-finite result")
	assert(math.abs(actual - expected) <= (eps or 1e-9), string.format("%s: expected %.6f got %.6f", label, expected, actual))
end

local function isFinite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- 1. Sanitize: finite clamp [0.5, 1.5], default 1 for non-numbers/NaN/Inf.
assert(Gap.sanitizeMultiplier(nil) == 1, "nil -> 1")
assert(Gap.sanitizeMultiplier("1.4") == 1, "string -> 1")
assert(Gap.sanitizeMultiplier({}) == 1, "table -> 1")
assert(Gap.sanitizeMultiplier(true) == 1, "boolean -> 1")
assert(Gap.sanitizeMultiplier(0 / 0) == 1, "NaN -> 1")
assert(Gap.sanitizeMultiplier(math.huge) == 1, "+Inf -> 1")
assert(Gap.sanitizeMultiplier(-math.huge) == 1, "-Inf -> 1")
approx(Gap.sanitizeMultiplier(0.5), 0.5, 1e-12, "clamp lower bound inclusive")
approx(Gap.sanitizeMultiplier(1.5), 1.5, 1e-12, "clamp upper bound inclusive")
approx(Gap.sanitizeMultiplier(1.0), 1.0, 1e-12, "1 preserved")
approx(Gap.sanitizeMultiplier(0.1), 0.5, 1e-12, "below range clamps to 0.5")
approx(Gap.sanitizeMultiplier(-4), 0.5, 1e-12, "negative clamps to 0.5")
approx(Gap.sanitizeMultiplier(2.0), 1.5, 1e-12, "above range clamps to 1.5")
approx(Gap.sanitizeMultiplier(999), 1.5, 1e-12, "huge finite clamps to 1.5")

-- 2. Scaled main gap: divide by sanitized multiplier, floor at MIN_BROADCAST_SPACING.
local FLOOR = Data.MIN_BROADCAST_SPACING
assert(FLOOR == 0.35, "expected MIN_BROADCAST_SPACING 0.35, got " .. tostring(FLOOR))

approx(Gap.scaleMainGapSeconds(12, 0.5, FLOOR), 24, 1e-9, "half multiplier doubles gap")
approx(Gap.scaleMainGapSeconds(12, 1.0, FLOOR), 12, 1e-9, "unit multiplier preserves gap")
approx(Gap.scaleMainGapSeconds(12, 1.5, FLOOR), 8, 1e-9, "1.5 multiplier shortens gap")
approx(Gap.scaleMainGapSeconds(10, 2.0, FLOOR), 10 / 1.5, 1e-9, "out-of-range multiplier sanitized before divide")
approx(Gap.scaleMainGapSeconds(10, 0.05, FLOOR), 20, 1e-9, "small multiplier sanitized to 0.5")
approx(Gap.scaleMainGapSeconds(10, nil, FLOOR), 10, 1e-9, "missing multiplier defaults to 1")
approx(Gap.scaleMainGapSeconds(10, 0 / 0, FLOOR), 10, 1e-9, "NaN multiplier defaults to 1")
approx(Gap.scaleMainGapSeconds(10, math.huge, FLOOR), 10, 1e-9, "+Inf multiplier defaults to 1")

-- Floor cannot be undercut even for tiny base gaps or max multiplier.
approx(Gap.scaleMainGapSeconds(0.2, 1.5, FLOOR), FLOOR, 1e-9, "tiny gap floored")
approx(Gap.scaleMainGapSeconds(0.0, 1.5, FLOOR), FLOOR, 1e-9, "zero gap floored")
approx(Gap.scaleMainGapSeconds(-5, 1.5, FLOOR), FLOOR, 1e-9, "negative gap floored")
approx(Gap.scaleMainGapSeconds(FLOOR, 1.5, FLOOR), FLOOR, 1e-9, "floor boundary preserved")
approx(Gap.scaleMainGapSeconds(0 / 0, 1.0, FLOOR), FLOOR, 1e-9, "NaN gap floored safely")
approx(Gap.scaleMainGapSeconds(math.huge, 0.5, FLOOR), FLOOR, 1e-9, "Inf gap floored safely")
approx(Gap.scaleMainGapSeconds(10, 1.0, 0), 10, 1e-9, "zero floor allowed")
-- Result is always finite and >= floor.
for _, baseGap in ipairs({ 0, 0.01, 0.35, 0.5, 2, 5, 19, 42, 95, 1000 }) do
	for _, mult in ipairs({ -10, 0, 0.1, 0.5, 0.75, 1, 1.25, 1.5, 3, math.huge, 0 / 0 }) do
		local g = Gap.scaleMainGapSeconds(baseGap, mult, FLOOR)
		assert(isFinite(g), "scaled gap must be finite")
		assert(g >= FLOOR - 1e-12, string.format("scaled gap %.6f below floor %.2f (base %.2f mult %s)", g, FLOOR, baseGap, tostring(mult)))
	end
end

-- 3. Monotonic: higher frequency multiplier -> equal or shorter main gap.
local multipliers = { 0.5, 0.6, 0.75, 0.9, 1.0, 1.1, 1.25, 1.4, 1.5 }
for _, baseGap in ipairs({ 0.5, 3.0, 8.5, 19.0, 42.0, 95.0, 250.0 }) do
	local prev = math.huge
	for _, mult in ipairs(multipliers) do
		local g = Gap.scaleMainGapSeconds(baseGap, mult, FLOOR)
		assert(g <= prev + 1e-12, string.format("non-monotonic gap for base %.2f at mult %.2f: %.6f > %.6f", baseGap, mult, g, prev))
		prev = g
	end
end
-- Strict monotonicity above the floor.
for _, baseGap in ipairs({ 3.0, 8.5, 19.0, 42.0, 95.0 }) do
	local gSlow = Gap.scaleMainGapSeconds(baseGap, 0.5, FLOOR)
	local gMid = Gap.scaleMainGapSeconds(baseGap, 1.0, FLOOR)
	local gFast = Gap.scaleMainGapSeconds(baseGap, 1.5, FLOOR)
	assert(gSlow > gMid and gMid > gFast, "expected strict ordering across multipliers")
end

-- 4. Preset main cadence under max multiplier still respects floor/spacing.
for presetName, spec in pairs(Data.PRESETS) do
	local fastest = Gap.scaleMainGapSeconds(spec.gapMin, 1.5, FLOOR)
	assert(fastest >= FLOOR, presetName .. " fastest main gap below floor")
	if spec.gapMin >= 1.0 then
		approx(fastest, spec.gapMin / 1.5, 1e-9, presetName .. " fastest gap uses sanitized 1.5")
	end
	-- 1.5 is the most aggressive allowed; 0.5 gives the longest gap.
	local slowest = Gap.scaleMainGapSeconds(spec.gapMax, 0.5, FLOOR)
	approx(slowest, spec.gapMax / 0.5, 1e-9, presetName .. " slowest gap uses sanitized 0.5")
end

-- 5. Integration guards: cluster gaps unchanged, rate/spacing caps preserved,
-- multiplier read from the authoritative Workspace attribute only.
local clusterReturn = "return rng:NextNumber(spec.clusterGapMin, spec.clusterGapMax)"
local clusterPos = string.find(source, clusterReturn, 1, true)
assert(clusterPos ~= nil, "cluster gap must remain rng:NextNumber(spec.clusterGapMin, spec.clusterGapMax)")

local nextGapStart = string.find(source, "local function nextGapSeconds", 1, true)
assert(nextGapStart ~= nil, "nextGapSeconds not found")
local nextGapEnd = string.find(source, "\nend", nextGapStart, true)
assert(nextGapEnd ~= nil, "nextGapSeconds end not found")
local nextGapBody = string.sub(source, nextGapStart, nextGapEnd)
assert(string.find(nextGapBody, "if isCluster then", 1, true) ~= nil, "cluster branch missing")
assert(string.find(nextGapBody, clusterReturn, 1, true) ~= nil, "cluster branch must not be scaled")
local mainScaleAt = string.find(nextGapBody, "scaleMainGapSeconds", 1, true)
assert(mainScaleAt ~= nil, "main branch must use pure scaleMainGapSeconds")
assert(mainScaleAt > string.find(nextGapBody, clusterReturn, 1, true), "scaleMainGapSeconds must apply to main gap only")
assert(string.find(nextGapBody, "Data.MIN_BROADCAST_SPACING", 1, true) ~= nil, "main gap must floor at MIN_BROADCAST_SPACING")
assert(string.find(nextGapBody, "currentFrequencyMultiplier()", 1, true) ~= nil, "main gap must use sanitized Workspace multiplier")

assert(string.find(source, 'Workspace:GetAttribute("StormLightningFrequencyMultiplier")', 1, true) ~= nil,
	"server must read StormLightningFrequencyMultiplier from Workspace")
assert(string.find(source, "now - lastBroadcastAt < Data.MIN_BROADCAST_SPACING", 1, true) ~= nil,
	"global MIN_BROADCAST_SPACING guard must remain")
assert(string.find(source, "#broadcastTimes >= Data.MAX_SERVER_RATE_PER_MINUTE", 1, true) ~= nil,
	"global MAX_SERVER_RATE_PER_MINUTE guard must remain")

-- Rate cap unchanged: 48/min ceiling, floor 0.35 s (the theoretical max rate at
-- the floor is ~171/min, so the 48/min cap remains the binding ceiling).
assert(Data.MAX_SERVER_RATE_PER_MINUTE == 48, "MAX_SERVER_RATE_PER_MINUTE expected 48")
assert(Data.MIN_BROADCAST_SPACING == 0.35, "MIN_BROADCAST_SPACING expected 0.35")
assert(Data.MIN_BROADCAST_SPACING < 1.5, "min spacing must remain below fastest main gap")

print(string.format("Lightning multiplier checks: OK (clamp [0.5, 1.5], floor %.2fs, floor/rate caps preserved)", FLOOR))
print("\nALL LIGHTNING-MULTIPLIER CHECKS PASSED")
