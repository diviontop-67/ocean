-- Pure Lune regression test for Revision 4 Section 59.3 (switch-loop
-- stability): 50 material-look switches must never accumulate multipliers,
-- mutate authored stage palettes, or change the baseline after returning to
-- NorthAtlanticV6. Runtime Instance-leak evidence (one OceanNear, one
-- SurfaceAppearance, stable Workspace counts) is recorded separately in
-- assets/final/look_matrix_2026-12-25/switch_loop_evidence.json.
-- Run: lune run tests/test_ocean_look_switch_loop.luau

local roblox = require("@lune/roblox")
Color3 = roblox.Color3
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
CFrame = roblox.CFrame

local LookProfiles = require("../src/water/StormOceanLookProfiles")
local VisualProfiles = require("../src/water/StormOceanVisualProfiles")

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

local PALETTE_COLOR_KEYS = {
	"Band0Dark", "Band0Light", "Band1Dark", "Band1Light",
	"Band2Dark", "Band2Light", "Band3Dark", "Band3Light",
	"FoamShadow", "FoamBody", "FoamBright", "Specular", "Fresnel",
}
local function colorKey(c)
	return string.format("%d,%d,%d",
		math.floor(c.R * 255 + 0.5),
		math.floor(c.G * 255 + 0.5),
		math.floor(c.B * 255 + 0.5))
end
local function paletteFingerprint(p)
	local parts = {}
	for _, key in ipairs(PALETTE_COLOR_KEYS) do
		local c = p[key]
		parts[#parts + 1] = key .. "=" .. colorKey(c)
	end
	return table.concat(parts, "|")
end

local stageOrder = VisualProfiles.StageOrder
local lookIds = LookProfiles.listLookIds()
check(#stageOrder == 5, "five weather stages available")
check(#lookIds == 3, "three looks available")
check(LookProfiles.DefaultLookId == "NorthAtlanticV6", "V6 remains default")

local baselinePalettes = {}
local baselineFingerprints = {}
for _, stageName in ipairs(stageOrder) do
	local palette = VisualProfiles.getPalette(stageName)
	baselinePalettes[stageName] = palette
	baselineFingerprints[stageName] = paletteFingerprint(palette)
end

local expectedByLook = {}
for _, lookId in ipairs(lookIds) do
	expectedByLook[lookId] = {}
	for _, stageName in ipairs(stageOrder) do
		local composed = LookProfiles.applyLookToStagePalette(
			VisualProfiles.getPalette(stageName), lookId)
		expectedByLook[lookId][stageName] = paletteFingerprint(composed)
	end
end

-- 50 switches (cycling V6 -> Abyssal -> Steel), composing with every stage
-- on every switch. No cumulative multiplier may drift.
local switchOrder = {}
for i = 1, 50 do
	local lookId = lookIds[((i - 1) % #lookIds) + 1]
	switchOrder[i] = lookId
	for _, stageName in ipairs(stageOrder) do
		local source = VisualProfiles.getPalette(stageName)
		local before = paletteFingerprint(source)
		local composed = LookProfiles.applyLookToStagePalette(source, lookId)
		check(paletteFingerprint(composed) == expectedByLook[lookId][stageName],
			string.format("switch %d %s/%s exact composition", i, lookId, stageName))
		check(paletteFingerprint(source) == before
			and paletteFingerprint(source) == baselineFingerprints[stageName],
			string.format("switch %d %s/%s source palette unmutated", i, lookId, stageName))
	end
end
check(#switchOrder == 50 and switchOrder[50] == "AbyssalGlass",
	"50-switch sequence ends on expected look")

-- Returning to V6 must reproduce the authored palette exactly for all stages.
for _, stageName in ipairs(stageOrder) do
	local v6 = LookProfiles.applyLookToStagePalette(
		VisualProfiles.getPalette(stageName), "NorthAtlanticV6")
	check(paletteFingerprint(v6) == baselineFingerprints[stageName],
		"post-50-switch V6 baseline exact " .. stageName)
	check(paletteFingerprint(VisualProfiles.getPalette(stageName)) == baselineFingerprints[stageName],
		"post-50-switch authored stage palette untouched " .. stageName)
end

-- Unknown ids must fail safely without mutating the baseline.
local unknown = LookProfiles.applyLookToStagePalette(
	VisualProfiles.getPalette("FullStorm"), "NotALook")
check(unknown ~= nil and paletteFingerprint(unknown) == baselineFingerprints.FullStorm,
	"unknown look falls back to untouched baseline else-case")
check(paletteFingerprint(VisualProfiles.getPalette("FullStorm")) == baselineFingerprints.FullStorm,
	"unknown look leaves authored FullStorm palette intact")

print(string.format("test_ocean_look_switch_loop: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d checks failed", failed))
end
