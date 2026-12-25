-- Pure Lune validation for the partitioned 20-component storm spectrum,
-- packet train library, effective period/group speed and debug hash.
-- Run: lune run tests/test_ocean_wave_packets.luau

local roblox = require("@lune/roblox")
Color3 = roblox.Color3
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
workspace = {
	GetServerTimeNow = function() return 1000.0 end,
	GetAttribute = function() return nil end,
}
game = { GetService = function() return {} end }
script = {}

local Profiles = require("../src/shared/SeaStateProfiles")
local Controller = require("../src/shared/SeaStateController")
local OceanWaves = require("../src/shared/OceanWaves")
local WaveMath = require("../src/shared/WaveMath")
local Config = require("../src/water/StormOceanConfig")
Controller.setProfiles(Profiles)
Controller.setClock(function() return 1000.0 end)
Config.SeaStateProfiles = Profiles
Config.SeaStateController = Controller
Controller.clearRareSet()
Controller.setEscalationConfig({ Enabled = false })
Controller.setState("VeryRough", 0, 1000)
Controller.update(1000)

local StormWaveSet = require("../src/water/StormWaveSet")

local passed, failed = 0, 0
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
	return finite(a) and finite(b) and math.abs(a - b) <= (eps or 1e-9)
end

local stormy = StormWaveSet.create(OceanWaves, Config, "stormy", {
	seed = 74021,
	referenceTime = 1000.0,
	presetRevision = 3,
	configVersion = 2,
})
stormy.stateSync(1000.0, true)

-- 1. Component bank size / layers / classes / uniqueness ------------------------
check(#stormy._waves == 20, "stormy bank has 20 partitioned components")
local layerCount, classCount = {}, {}
for _, w in ipairs(stormy._waves) do
	layerCount[w.Layer] = (layerCount[w.Layer] or 0) + 1
	classCount[w.Class] = (classCount[w.Class] or 0) + 1
	check(finite(w.wavelength) and w.wavelength > 0, "valid wavelength " .. tostring(w.Key))
	check(finite(w.angularFrequency) and w.angularFrequency > 0, "valid omega " .. tostring(w.Key))
	check(finite(w.effectivePeriod) and near(w.effectivePeriod, 2 * math.pi / (w.angularFrequency * stormy.config.timeScale), 1e-9),
		"effectivePeriod matches timeScale for " .. tostring(w.Key))
	check(finite(w.groupSpeed) and near(w.groupSpeed, 0.5 * w.angularFrequency / w.wavenumber, 1e-9),
		"deep-water groupSpeed = omega/(2k) for " .. tostring(w.Key))
end
check(layerCount.LongSwell == 5, "5 long-swell components (incl. 3 packet trains)")
check(layerCount.CrossSwell == 3 and layerCount.WindSea == 4, "cross/wind partitions expanded")
check(layerCount.ShortChop == 4 and layerCount.MicroDetail == 4, "chop/micro partitions expanded")
check(classCount.small == 8 and classCount.medium == 7 and classCount.big == 4 and classCount.huge == 1,
	"class counts 8/7/4/1")

-- Partition variance shares from config match live VeryRough energy.
local shares = stormy.layerVarianceShares
local expectedShares = Config.Spectrum.PartitionVarianceShare
for layer, expected in pairs(expectedShares) do
	check(shares[layer] ~= nil and math.abs(shares[layer] - expected) < 0.01,
		string.format("partition %s variance share %.4f ~= %.4f", layer, shares[layer] or -1, expected))
end

-- 2. Packet library: three trains, distinct velocities/envelopes/modulation ----
local packets = {}
for _, w in ipairs(stormy._waves) do
	if w.packet ~= nil then
		packets[#packets + 1] = w
	end
end
check(#packets == 3, "exactly 3 packet-library trains active in stormy")
local seenSpeeds, seenKeys = {}, {}
for _, w in ipairs(packets) do
	local p = w.packet
	check(type(p.key) == "string" and p.key ~= "", "packet key present")
	seenKeys[p.key] = (seenKeys[p.key] or 0) + 1
	check(not seenSpeeds[p.groupSpeed] or math.abs(seenSpeeds[p.groupSpeed] - p.groupSpeed) > 1e-6,
		"packet trains have distinct group speeds")
	seenSpeeds[p.groupSpeed] = p.groupSpeed
	check(near(p.groupSpeed, 0.5 * w.angularFrequency / w.wavenumber * (Config.Spectrum.PacketLibrary[p.key].groupSpeedScale or 1), 1e-9),
		"packet group speed uses physical deep-water relation * scale")
	check(p.modDepth > 0 and p.modDepth <= 0.5, "slow envelope modulation enabled")
	check(p.modRate > 0, "modulation rate positive")
	check(near(p.modRate * p.wrapLength / (2 * math.pi), math.floor(p.modRate * p.wrapLength / (2 * math.pi) + 0.5), 1e-9),
		"modulation has integer cycles per wrap (no discontinuity)")
	check(p.sigmaAlong > 0 and p.sigmaCross > 0, "independent along/cross sigmas")
end
check(seenKeys.PrimarySwell == 1 and seenKeys.SecondarySwell == 1 and seenKeys.LongShelf == 1,
	"all three packet library keys resolved once")

-- 3. Pure packet helpers: group speed, epoch quantization, envelope + gradient --
check(StormWaveSet.packetGroupSpeed(0, 1, 1) == 0, "zero omega -> zero group speed")
check(StormWaveSet.packetGroupSpeed(1, 0, 1) == 0, "zero k -> zero group speed")
check(near(StormWaveSet.packetGroupSpeed(2.0, 1.0, 1.0), 1.0), "packetGroupSpeed = 0.5*omega/k")
check(near(StormWaveSet.packetGroupSpeed(2.0, 1.0, 1.5), 1.5), "packetGroupSpeed scale applied")
check(near(StormWaveSet.packetGroupSpeed(2.0, 1.0, 999), 4.0), "packetGroupSpeed scale clamped to 4")

local wrap, speed, timeScale = 3200, 8.0, 1.14
local epochA, period = StormWaveSet.packetReferenceEpoch(1000.0, wrap, speed, timeScale)
local midA = epochA + period * 0.25
local midB = midA + period * 0.5
local epochB = StormWaveSet.packetReferenceEpoch(midA, wrap, speed, timeScale)
local epochC = StormWaveSet.packetReferenceEpoch(midA + period * 1.1, wrap, speed, timeScale)
check(near(period, wrap / (speed * timeScale), 1e-9), "packet real period = wrap/(speed*timeScale)")
check(near(epochA, epochB, 1e-9), "reference epoch quantized within one wrap period")
check(near(epochC - epochA, period, 1e-9), "next epoch advances by exactly one wrap period")
check(near(StormWaveSet.packetReferenceEpoch(midB, wrap, speed, timeScale), epochA, 1e-9),
	"reference epoch constant across the wrap interval")

local packet = packets[1].packet
local dirX, dirZ = packets[1].directionX, packets[1].directionZ
local ts = timeScale
local t0 = 1000.0
local centerS = packet.s0 + packet.groupSpeed * (t0 * ts - packet.referenceTime * ts) + packet.wrapLength * 0.5
local envCenter = StormWaveSet.packetEnvelopeAt(
	packet, dirX, dirZ,
	centerS * dirX, centerS * dirZ,
	t0 * ts, ts
)
check(envCenter > 0.7 and envCenter <= 1.25, "packet envelope peaks near its moving center")
local t1 = t0 + wrap / (packet.groupSpeed * ts)
local e0 = StormWaveSet.packetEnvelopeAt(packet, dirX, dirZ, 100.0, -37.0, t0 * ts, ts)
local e1 = StormWaveSet.packetEnvelopeAt(packet, dirX, dirZ, 100.0, -37.0, t1 * ts, ts)
check(near(e0, e1, 1e-9), "packet envelope repeats continuously after one wrap period")

-- Gradient vs central finite difference of the pure envelope helper.
local function envOnly(x, z)
	local e = StormWaveSet.packetEnvelopeAt(packet, dirX, dirZ, x, z, t0 * ts, ts)
	return e
end
local gx, gz = 137.25, -81.5
local h = 0.05
local e, dex, dez = StormWaveSet.packetEnvelopeAt(packet, dirX, dirZ, gx, gz, 1000.0 * timeScale, timeScale)
local fdx = (envOnly(gx + h, gz) - envOnly(gx - h, gz)) / (2 * h)
local fdz = (envOnly(gx, gz + h) - envOnly(gx, gz - h)) / (2 * h)
check(near(dex, fdx, 1e-5) and near(dez, fdz, 1e-5), "packet envelope gradient matches finite difference")
check(finite(e) and e >= 0 and e <= 1.25, "packet envelope bounded/finite")

-- 4. Determinism + phase continuity + debug hash + effective period/speed -------
local stormyAgain = StormWaveSet.create(OceanWaves, Config, "stormy", {
	seed = 74021,
	referenceTime = 1000.0,
	presetRevision = 3,
	configVersion = 2,
})
stormyAgain.stateSync(1000.0, true)
check(StormWaveSet.debugHash(stormy) == StormWaveSet.debugHash(stormyAgain), "same identity -> same debug hash")
local hashBefore = StormWaveSet.debugHash(stormy)
local stormyOther = StormWaveSet.create(OceanWaves, Config, "stormy", {
	seed = 74022,
	referenceTime = 1000.0,
	presetRevision = 3,
	configVersion = 2,
})
stormyOther.stateSync(1000.0, true)
check(StormWaveSet.debugHash(stormyOther) ~= hashBefore, "different seed -> different debug hash")
check(stormy.debugHashString == hashBefore, "debug hash stored on waveSet")

for i = 1, #stormy._waves do
	local a, b = stormy._waves[i], stormyAgain._waves[i]
	check(a.Key == b.Key and near(a.phase, b.phase, 1e-12), "deterministic key/phase " .. tostring(a.Key))
	check(near(a.directionX, b.directionX, 1e-12) and near(a.directionZ, b.directionZ, 1e-12), "deterministic direction")
	if a.packet ~= nil then
		check(near(a.packet.referenceTime, b.packet.referenceTime, 1e-12), "deterministic packet epoch")
	end
end

-- Effective period / group speed helpers (raw clock applies timeScale once).
local omega, k = 1.25, 0.05
check(near(WaveMath.EffectiveGroupSpeed(omega, k, 1.12), 0.5 * (omega / k) * 1.12, 1e-12), "WaveMath.EffectiveGroupSpeed")
check(WaveMath.EffectiveGroupSpeed(0, k, 1) == 0 and WaveMath.EffectiveGroupSpeed(omega, 0, 1) == 0, "EffectiveGroupSpeed guards")
check(near(WaveMath.EffectivePeriod(omega, 1.12), WaveMath.NominalPeriod(omega) / 1.12, 1e-12), "EffectivePeriod contract")

-- Calm preset omits the huge packet but keeps the other two trains.
local calm = StormWaveSet.create(OceanWaves, Config, "calm", { seed = 74021, referenceTime = 1000.0 })
calm.stateSync(1000.0, true)
local calmPackets, calmHuge = 0, 0
for _, w in ipairs(calm._waves) do
	if w.packet ~= nil then calmPackets += 1 end
	if w.Class == "huge" then calmHuge += 1 end
end
check(#calm._waves == 19 and calmHuge == 0, "calm has 19 components with no huge class")
check(calmPackets == 2, "calm keeps SecondarySwell + LongShelf packet trains")

print(string.format("test_ocean_wave_packets: %d passed, %d failed", passed, failed))
if failed > 0 then
	error("test_ocean_wave_packets failed: " .. tostring(failed))
end
