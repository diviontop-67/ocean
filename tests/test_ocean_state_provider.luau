-- Pure/mock Lune tests for OceanStateProvider canonical wave identity.
local Provider = require("../src/server/OceanStateProvider")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end

local workspaceAttrs = {}
local mockWorkspace = {
	SetAttribute = function(_self, name, value) workspaceAttrs[name] = value end,
	GetAttribute = function(_self, name) return workspaceAttrs[name] end,
	FindFirstChild = function(_self, name) return nil end,
}

local createCalls = 0
local failPreset = nil
local mockWaveSetModule = {
	create = function(_waves, _config, preset, opts)
		createCalls += 1
		if preset == failPreset then
			error("build failed")
		end
		return {
			presetName = preset,
			referenceTime = opts.referenceTime,
			seed = opts.seed,
			presetRevision = opts.presetRevision,
			configVersion = opts.configVersion,
			_waves = {
				{ Key = "Swell", wavelength = 180, amplitude = 2, directionX = 1, directionZ = 0, phase = 0.2 },
				{ Key = "Chop", wavelength = 24, amplitude = 0.3, directionX = 0.2, directionZ = 1, phase = 1.1 },
			},
		}
	end,
}
local mockConfig = {
	Seed = 74021,
	WavePreset = "stormy",
	PresetOverrides = { calm = {}, normal = {}, stormy = {} },
}
local mockWaves = {}

Provider.resetDefault()
local provider, err = Provider.new({
	oceanWaves = mockWaves,
	config = mockConfig,
	stormWaveSet = mockWaveSetModule,
	workspace = mockWorkspace,
	seed = 12345,
	epoch = 1000.5,
	preset = "stormy",
})
check(provider ~= nil and err == nil, "provider constructs with injected deps")
check(provider:getPreset() == "stormy" and provider:getIdentity().Seed == 12345, "initial preset + seed")
check(provider:getIdentity().Epoch == 1000.5, "canonical epoch preserved")
check(provider:getIdentity().PresetRevision == 0, "preset revision starts 0")
check(provider:getWaveSet().referenceTime == 1000.5 and provider:getWaveSet().seed == 12345,
	"wave set built with canonical seed/epoch")
check(provider:getBankHash() ~= "empty", "bank hash computed")
check(workspaceAttrs.OceanWaveSeed == 12345 and workspaceAttrs.OceanWaveEpoch == 1000.5,
	"identity attributes published")
check(workspaceAttrs.OceanPresetRevision == 0 and workspaceAttrs.StormOceanPresetName == "stormy",
	"preset attrs published")

local hash1 = provider:getBankHash()
check(provider:setPreset("calm") == true, "valid preset change accepted")
check(provider:getPreset() == "calm" and provider:getIdentity().PresetRevision == 1, "preset revision bumped")
check(provider:getIdentity().Seed == 12345 and provider:getIdentity().Epoch == 1000.5,
	"seed/epoch stable across preset change")
check(provider:getWaveSet().presetName == "calm" and provider:getWaveSet().presetRevision == 1,
	"rebuilt wave set uses same epoch and new revision")
check(provider:getBankHash() ~= hash1, "bank hash tracks rebuilt spectrum")
check(provider:setPreset("calm") == false, "same preset is a no-op")
check(provider:setPreset("bogus") == false, "unknown preset rejected")
check(provider:getIdentity().PresetRevision == 1, "rejected preset does not bump revision")

failPreset = "normal"
local beforeCalls = createCalls
check(provider:setPreset("normal") == false, "failed build rejected")
check(provider:getPreset() == "calm" and provider:getIdentity().PresetRevision == 1,
	"failed build restores preset and revision")
check(provider:getWaveSet().presetName == "calm", "failed build restores wave set")
check(createCalls >= beforeCalls + 2, "rollback rebuilt previous preset")

-- Singleton default behavior with reset.
Provider.resetDefault()
local def1 = Provider.getDefault({
	oceanWaves = mockWaves, config = mockConfig, stormWaveSet = mockWaveSetModule,
	workspace = mockWorkspace, seed = 55, epoch = 2000, preset = "normal",
})
local def2 = Provider.getDefault({
	oceanWaves = mockWaves, config = mockConfig, stormWaveSet = mockWaveSetModule,
	workspace = mockWorkspace, seed = 99, epoch = 9999, preset = "stormy",
})
check(def1 ~= nil and def1 == def2, "getDefault returns one shared singleton")
check(def1:getIdentity().Seed == 55 and def1:getIdentity().Epoch == 2000,
	"second getDefault call does not replace canonical identity")
Provider.resetDefault()
check(Provider.getDefault == Provider.getDefault, "resetDefault callable")

print(string.format("test_ocean_state_provider: %d passed, %d failed", passed, failed))
if failed > 0 then error("OceanStateProvider assertions failed") end
