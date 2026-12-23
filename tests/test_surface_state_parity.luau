-- Pure Lune parity validation for TEMPEST TIDE OceanWaves.getSurfaceState /
-- WaterSurfaceSampler fused sampling:
--   * legacy getSurfaceInfo + getFlow vs fused getSurfaceState across 100+
--     deterministic points (crossed swell directions, shoaling depths,
--     localized wave packet active/inactive, low/high compression)
--   * y / normal / velocity / jacobian / foam / residual / confidence parity
--   * WaterSurfaceSampler.sampleOcean uses the fused path once, adds
--     meanWaterLevel + currentVelocity exactly once, and applies timeScale once
-- Run: lune run tests/test_surface_state_parity.luau

local roblox = require("@lune/roblox")
Color3 = roblox.Color3
Vector3 = roblox.Vector3
CFrame = roblox.CFrame

local CLOCK = 1000.0
local attrs = {}
local workspaceMock = {}
function workspaceMock:GetServerTimeNow()
	return CLOCK
end
function workspaceMock:GetAttribute(name)
	return attrs[name]
end
function workspaceMock:SetAttribute(name, value)
	attrs[name] = value
end
workspace = workspaceMock
Workspace = workspaceMock
game = { GetService = function(_, _name) return {} end }
script = {}

local OceanWaves = require("../src/shared/OceanWaves")
local WaterSurfaceSampler = require("../src/shared/WaterSurfaceSampler")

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
local function finiteNumber(v)
	return type(v) == "number" and v == v and math.abs(v) < math.huge
end
local function finiteVec(v)
	return v ~= nil
		and finiteNumber(v.X) and finiteNumber(v.Y) and finiteNumber(v.Z)
end
local function near(a, b, eps)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or 1e-9)
end
local function clamp01(v)
	if v < 0 then return 0 elseif v > 1 then return 1 end
	return v
end

-- Shared wave sets -----------------------------------------------------------
local deep = OceanWaves.createWaveSet("normal", {
	seed = 74021,
	windDirection = 0.2,
})
local shoal = OceanWaves.createWaveSet("normal", {
	seed = 99117,
	windDirection = math.rad(117),
	depthFunction = function(x, z)
		return math.clamp(18.0 + 16.0 * math.sin(x * 0.013 + z * 0.017), 2.0, 40.0)
	end,
})
local stormyBase = OceanWaves.createWaveSet("stormy", {
	seed = 4207,
	windDirection = math.rad(-115),
})
local crossing = OceanWaves.createWaveSet("calm", {
	seed = 1337,
	windDirection = math.pi * 0.5 + 0.35,
	timeScale = 1.35,
})
local compressionSet = OceanWaves.createWaveSet("stormy", {
	seed = 424242,
	windDirection = math.rad(63),
	steepness = 0.96,
	amplitudeScale = 1.9,
})

-- Deterministic point list ----------------------------------------------------
local points = {}
local function addPoint(waveSet, x, z, t, tag)
	points[#points + 1] = { waveSet = waveSet, x = x, z = z, t = t, tag = tag }
end
local function addGrid(waveSet, tag, countX, countZ, x0, dx, z0, dz, times)
	for ti = 1, #times do
		for ix = 0, countX - 1 do
			for iz = 0, countZ - 1 do
				addPoint(
					waveSet,
					x0 + ix * dx + iz * 3.5,
					z0 + iz * dz - ix * 2.25,
					times[ti] + ix * 1.3 - iz * 0.7,
					tag
				)
			end
		end
	end
end

addGrid(deep, "deep", 5, 5, -130, 55, -140, 48, { 1000.0, 1023.7 })
addGrid(shoal, "shoal", 5, 5, -110, 52, -120, 44, { 860.0, 884.3 })
addGrid(stormyBase, "stormy", 5, 5, -120, 58, -150, 50, { 1120.0, 1147.1 })
addGrid(crossing, "crossing", 5, 5, -95, 47, -100, 41, { 700.0, 731.5 })

-- Guaranteed shallow / deep shoaling samples.
addPoint(shoal, -121.0, 0.0, 1000.5, "shoal-min")
addPoint(shoal, 121.0, 0.0, 1000.5, "shoal-max")

-- Localized wave packet: attach to the strongest component of a stormy clone.
local stormyPacket = OceanWaves.clone(stormyBase)
local packetWaveIndex = 1
local bestAmp = -1
for i = 1, #stormyPacket._waves do
	if stormyPacket._waves[i].amplitude > bestAmp then
		bestAmp = stormyPacket._waves[i].amplitude
		packetWaveIndex = i
	end
end
local packetWave = stormyPacket._waves[packetWaveIndex]
local packet = {
	s0 = 12.0,
	u0 = -8.0,
	groupSpeed = 5.0,
	sigmaAlong = 42.0,
	sigmaCross = 28.0,
	wrapLength = 1200.0,
	referenceTime = 0.0,
}
packetWave.packet = packet

local function packetEnv(s, u, timeSeconds)
	local scale = stormyPacket.config.timeScale
	local tScaled = timeSeconds * scale
	local tRef = (packet.referenceTime or 0.0) * scale
	local rel = (s - packet.s0 - packet.groupSpeed * (tScaled - tRef)) / packet.wrapLength
	rel -= math.floor(rel)
	local sRel = (rel - 0.5) * packet.wrapLength
	local a = sRel / packet.sigmaAlong
	local b = (u - packet.u0) / packet.sigmaCross
	return math.exp(-(a * a + b * b))
end

local packetDirX = packetWave.directionX
local packetDirZ = packetWave.directionZ
local function packetBaseFromSU(s, u)
	return packetDirX * s - packetDirZ * u, packetDirZ * s + packetDirX * u
end

local packetT = 20.0
local packetTMean = packetT * stormyPacket.config.timeScale
local packetSCenter = packet.s0 + packet.groupSpeed * packetTMean + 0.5 * packet.wrapLength
local centerX, centerZ = packetBaseFromSU(packetSCenter, packet.u0)
local farX, farZ = packetBaseFromSU(packetSCenter + 400.0, packet.u0)
addPoint(stormyPacket, centerX, centerZ, packetT, "packet-center")
addPoint(stormyPacket, farX, farZ, packetT, "packet-far")

-- Pick a halo point where the envelope is active and measurably changes height.
local haloScratch = OceanWaves.newSampleTable()
local haloOffsets = {
	{ 25.0, 10.0 }, { 25.0, -10.0 }, { 40.0, 0.0 }, { -25.0, 10.0 },
	{ 0.0, 20.0 }, { 35.0, 15.0 }, { -35.0, -15.0 }, { 50.0, 5.0 },
}
local haloPoint = nil
for _, off in ipairs(haloOffsets) do
	local s = packetSCenter + off[1]
	local u = packet.u0 + off[2]
	local x, z = packetBaseFromSU(s, u)
	local withPacket = OceanWaves.getSurfaceState(stormyPacket, x, z, packetT, nil, haloScratch)
	local withY = withPacket.y
	local withoutPacket = OceanWaves.getSurfaceState(stormyBase, x, z, packetT, nil, haloScratch)
	if math.abs(withY - withoutPacket.y) > 1e-3 then
		haloPoint = { x = x, z = z, s = s, u = u }
		break
	end
end
check(haloPoint ~= nil, "found an active packet halo point that changes height")
if haloPoint == nil then
	local x, z = packetBaseFromSU(packetSCenter + 25.0, packet.u0 + 10.0)
	haloPoint = { x = x, z = z, s = packetSCenter + 25.0, u = packet.u0 + 10.0 }
end
addPoint(stormyPacket, haloPoint.x, haloPoint.z, packetT, "packet-active")
local envCenter = packetEnv(packetSCenter, packet.u0, packetT)
local envHalo = packetEnv(haloPoint.s, haloPoint.u, packetT)
local envFar = packetEnv(packetSCenter + 400.0, packet.u0, packetT)
check(envCenter > 0.99, "packet center envelope ~= 1 (got " .. tostring(envCenter) .. ")")
check(envHalo > 0.3, "packet halo envelope active (got " .. tostring(envHalo) .. ")")
check(envFar < 1e-3, "packet far envelope inactive (got " .. tostring(envFar) .. ")")

-- Scan for high/low compression (J) extremes on a steep stormy set.
local scanScratch = OceanWaves.newSampleTable()
local minJ, minPoint = math.huge, nil
local maxJ, maxPoint = -math.huge, nil
for ti = 1, 2 do
	local t = 900.0 + ti * 37.25
	for ix = 0, 14 do
		local x = -140.0 + ix * 20.0
		for iz = 0, 14 do
			local z = -140.0 + iz * 20.0
			local s = OceanWaves.getSurfaceState(compressionSet, x, z, t, nil, scanScratch)
			if s.jacobian < minJ then
				minJ = s.jacobian
				minPoint = { x = x, z = z, t = t }
			end
			if s.jacobian > maxJ then
				maxJ = s.jacobian
				maxPoint = { x = x, z = z, t = t }
			end
		end
	end
end
check(minPoint ~= nil and maxPoint ~= nil, "compression scan found J extremes")
check(minJ < 0.99, "scan found compressed region (minJ=" .. tostring(minJ) .. ")")
check(maxJ > 1.01, "scan found expanded region (maxJ=" .. tostring(maxJ) .. ")")
if minPoint ~= nil then
	addPoint(compressionSet, minPoint.x, minPoint.z, minPoint.t, "compression-low-J")
end
if maxPoint ~= nil then
	addPoint(compressionSet, maxPoint.x, maxPoint.z, maxPoint.t, "compression-high-J")
end

-- Forced foam set: threshold above any J so foamSource = 1 and foamMask scales.
local foamSet = OceanWaves.clone(compressionSet)
foamSet.config.foamThreshold = 100.0
foamSet.config.foamFalloff = 0.5
foamSet.config.foamMultiplier = 0.5
local foamPoints = {}
for i = 0, 1 do
	for j = 0, 1 do
		local fp = { x = -77.0 + i * 61.0, z = -33.0 - j * 47.0, t = 777.0 + i * 3.1 }
		foamPoints[#foamPoints + 1] = fp
		addPoint(foamSet, fp.x, fp.z, fp.t, "foam")
	end
end

check(#points >= 100, "at least 100 deterministic parity points (got " .. tostring(#points) .. ")")

-- 1. Legacy vs fused parity sweep --------------------------------------------
local legacyScratch = OceanWaves.newSampleTable()
local fusedScratch = OceanWaves.newSampleTable()
local sawDeepDepth = false
local sawShoalShallow = false
local sawShoalDeep = false
local sawLowJ = false
local sawHighJ = false
local sawFoam = false
local maxLegacyParityError = 0.0

local function trackError(d)
	if d > maxLegacyParityError then maxLegacyParityError = d end
end

for i = 1, #points do
	local pt = points[i]
	local ws = pt.waveSet
	local x, z, t = pt.x, pt.z, pt.t

	local legacy = OceanWaves.getSurfaceInfo(ws, x, z, t, nil, legacyScratch)
	local flow = OceanWaves.getFlow(ws, x, z, t)
	local fused = OceanWaves.getSurfaceState(ws, x, z, t, nil, fusedScratch)
	local label = pt.tag .. "#" .. tostring(i)

	-- World / base coordinates and height.
	check(finiteNumber(fused.y), label .. " fused y finite")
	check(finiteVec(fused.normal) and finiteVec(fused.tangent) and finiteVec(fused.bitangent), label .. " fused frames finite")
	check(finiteVec(fused.velocity), label .. " fused velocity finite")
	check(finiteNumber(fused.jacobian) and finiteNumber(fused.foamSource) and finiteNumber(fused.breaking), label .. " fused scalar fields finite")
	check(finiteNumber(fused.depth) and finiteNumber(fused.residual) and finiteNumber(fused.heightConfidence), label .. " fused diagnostics finite")

	local dy = math.abs(fused.y - legacy.y)
	trackError(dy)
	check(dy <= 1e-9, label .. " y parity (err=" .. tostring(dy) .. ")")
	check(near(fused.x, x, 0.0) and near(fused.z, z, 0.0), label .. " Eulerian x/z are requested coords")
	check(near(legacy.x, x, 0.0) and near(legacy.z, z, 0.0), label .. " legacy Eulerian x/z")
	check(near(fused.baseX, legacy.baseX, 1e-9) and near(fused.baseZ, legacy.baseZ, 1e-9), label .. " baseX/baseZ parity")
	check(near(fused.iterations, legacy.iterations, 0.0), label .. " fixed-point iterations parity")
	check(near(fused.polishIterations, legacy.polishIterations, 0.0), label .. " polish iterations parity")
	check(near(fused.depth, legacy.depth, 1e-12), label .. " depth parity")

	-- Normal / tangent frame.
	local normalDot = fused.normal:Dot(legacy.normal)
	trackError(math.abs(1.0 - normalDot))
	check(normalDot >= 0.9999, label .. " normal dot parity (" .. tostring(normalDot) .. ")")
	check(near(fused.normal.Magnitude, 1.0, 1e-5), label .. " normal unit length")
	check(fused.normal.Y > 0.0, label .. " normal +Y up")

	-- Velocity: fused vs getFlow and vs legacy getSurfaceInfo.velocity.
	local vdiff = (fused.velocity - flow).Magnitude
	trackError(vdiff)
	check(vdiff <= 1e-5, label .. " velocity parity vs getFlow (err=" .. tostring(vdiff) .. ")")
	check((legacy.velocity - flow).Magnitude <= 1e-5, label .. " getSurfaceInfo carries velocity")
	local vmag = fused.velocity.Magnitude
	check(vmag > 1e-6, label .. " velocity nonzero in stormy/deep ocean")

	-- Jacobian / foam fields.
	local jdiff = math.abs(fused.jacobian - legacy.jacobian)
	trackError(jdiff)
	check(jdiff <= 1e-9, label .. " jacobian parity (err=" .. tostring(jdiff) .. ")")
	check(near(fused.foamSource, legacy.foamSource, 1e-9), label .. " foamSource parity")
	check(near(fused.breaking, legacy.breaking, 1e-9), label .. " breaking parity")
	check(near(fused.breaking, fused.foamSource, 1e-12), label .. " breaking == foamSource")
	check(near(fused.foamMask, legacy.foamMask, 1e-9), label .. " foamMask parity")

	-- Residual / confidence diagnostics.
	local rdiff = math.abs(fused.residual - legacy.residual)
	trackError(rdiff)
	check(rdiff <= 1e-9, label .. " residual parity (err=" .. tostring(rdiff) .. ")")
	check(near(fused.heightConfidence, legacy.heightConfidence, 1e-9), label .. " confidence parity")
	check(near(fused.heightConfidence, clamp01(1.0 - fused.residual / 0.25), 1e-9), label .. " confidence formula")
	check(fused.residual >= 0.0 and finiteNumber(fused.residual), label .. " residual non-negative finite")

	-- Coverage tracking.
	if pt.tag == "deep" then
		if fused.depth > 100.0 then sawDeepDepth = true end
	elseif pt.tag == "shoal" or pt.tag == "shoal-min" or pt.tag == "shoal-max" then
		if fused.depth < 20.0 then sawShoalShallow = true end
		if fused.depth > 25.0 then sawShoalDeep = true end
	end
	if fused.jacobian < 0.99 then sawLowJ = true end
	if fused.jacobian > 1.01 then sawHighJ = true end
	if fused.foamSource > 0.0 then sawFoam = true end
end

check(sawDeepDepth, "deep water points covered (depth > 100)")
check(sawShoalShallow, "shoal points covered (depth < 20)")
check(sawShoalDeep, "deep shoal points covered (depth > 25)")
check(sawLowJ, "high compression (J < 0.99) points covered")
check(sawHighJ, "low compression (J > 1.01) points covered")
check(sawFoam, "nonzero foamSource points covered")

-- Foam scaling on forced-foam set (threshold above all J => source 1).
for _, fp in ipairs(foamPoints) do
	local s = OceanWaves.getSurfaceState(foamSet, fp.x, fp.z, fp.t, nil, fusedScratch)
	check(near(s.foamSource, 1.0, 1e-9), "forced foamSource == 1")
	check(near(s.foamMask, 0.5, 1e-9), "foamMask == clamp(foamSource * foamMultiplier)")
	check(near(s.breaking, s.foamSource, 1e-12), "forced breaking == foamSource")
end

-- Options passthrough agrees between legacy and fused (no polish).
local optOpts = { iterations = 2, polish = false }
local legacyNoPolish = OceanWaves.getSurfaceInfo(deep, -140.25, -70.5, 1000.25, optOpts, legacyScratch)
local flowNoPolish = OceanWaves.getFlow(deep, -140.25, -70.5, 1000.25, optOpts)
local fusedNoPolish = OceanWaves.getSurfaceState(deep, -140.25, -70.5, 1000.25, optOpts, fusedScratch)
check(fusedNoPolish.iterations == 2 and fusedNoPolish.polishIterations == 0, "opts iterations/polish respected")
check(legacyNoPolish.iterations == 2 and legacyNoPolish.polishIterations == 0, "legacy opts respected")
check(near(fusedNoPolish.y, legacyNoPolish.y, 1e-9), "opts y parity")
check((fusedNoPolish.velocity - flowNoPolish).Magnitude <= 1e-5, "opts velocity parity")
check(near(fusedNoPolish.jacobian, legacyNoPolish.jacobian, 1e-9), "opts jacobian parity")

-- Scratch out-parameter is reused and fully overwritten ----------------------
local reusable = OceanWaves.newSampleTable()
local outRet = OceanWaves.getSurfaceState(deep, 10.5, -20.25, 950.0, nil, reusable)
check(outRet == reusable, "getSurfaceState returns provided out table")
local freshA = OceanWaves.getSurfaceState(deep, 10.5, -20.25, 950.0)
check(near(reusable.y, freshA.y, 1e-12), "out table y matches fresh allocation")
check((reusable.velocity - freshA.velocity).Magnitude <= 1e-12, "out table velocity matches fresh allocation")
local outRet2 = OceanWaves.getSurfaceState(stormyPacket, haloPoint.x, haloPoint.z, packetT, nil, reusable)
check(outRet2 == reusable, "same out table reused for different waveSet")
local freshB = OceanWaves.getSurfaceState(stormyPacket, haloPoint.x, haloPoint.z, packetT)
check(near(reusable.y, freshB.y, 1e-12), "reused out table fully overwritten (y)")
check(near(reusable.x, freshB.x, 0.0) and near(reusable.z, freshB.z, 0.0), "reused out table x/z overwritten")
check(near(reusable.jacobian, freshB.jacobian, 1e-12), "reused out table jacobian overwritten")
check((reusable.velocity - freshB.velocity).Magnitude <= 1e-12, "reused out table velocity overwritten")
check(near(reusable.depth, freshB.depth, 1e-12), "reused out table depth overwritten")
check(near(reusable.residual, freshB.residual, 1e-15), "reused out table residual overwritten")

-- 2. WaterSurfaceSampler.sampleOcean fused semantics --------------------------
local meanLevel = 1.25
local current = Vector3.new(2.0, 0.0, -1.0)
WaterSurfaceSampler.reset()
WaterSurfaceSampler.configure({
	waveSet = crossing,
	meanWaterLevel = meanLevel,
	currentVelocity = current,
})

local rawT = 321.5
local scale = crossing.config.timeScale
check(math.abs(scale - 1.0) > 0.1, "crossing wave set has non-unit timeScale")
local samplePos = nil
local fusedRaw = nil
local fusedScaled = nil
for i = 1, 24 do
	local x = -150.0 + i * 12.7
	local z = -90.0 - i * 8.3
	local a = OceanWaves.getSurfaceState(crossing, x, z, rawT, nil, fusedScratch)
	local aY = a.y
	local aV = a.velocity
	local aNormal = a.normal
	local aFoamMask = a.foamMask
	local aBreaking = a.breaking
	local aJacobian = a.jacobian
	local b = OceanWaves.getSurfaceState(crossing, x, z, rawT * scale, nil, fusedScratch)
	if math.abs(aY - b.y) > 1e-3 then
		samplePos = Vector3.new(x, 0.0, z)
		fusedRaw = { y = aY, velocity = aV, normal = aNormal, foamMask = aFoamMask, breaking = aBreaking, jacobian = aJacobian }
		fusedScaled = { y = b.y }
		break
	end
end
check(samplePos ~= nil, "found point where double-applying timeScale differs")
if samplePos == nil then
	samplePos = Vector3.new(-100.5, 0.0, -120.25)
	local a = OceanWaves.getSurfaceState(crossing, samplePos.X, samplePos.Z, rawT, nil, fusedScratch)
	fusedRaw = { y = a.y, velocity = a.velocity, normal = a.normal, foamMask = a.foamMask, breaking = a.breaking, jacobian = a.jacobian }
	fusedScaled = { y = a.y }
end

local samplerOut = {}
local ocean = WaterSurfaceSampler.sampleOcean(samplePos, rawT, samplerOut)
check(ocean == samplerOut, "sampleOcean fills provided out table")
check(ocean.Valid == true, "sampleOcean Valid")
check(WaterSurfaceSampler.getRegionBlend(samplePos) == 1.0, "ocean point is in full ocean region")

-- Height = fused y + meanWaterLevel exactly once.
check(near(ocean.Height, fusedRaw.y + meanLevel, 1e-6), "sampleOcean Height = fused y + meanWaterLevel once")
check(math.abs(ocean.Height - (fusedRaw.y + meanLevel * 2.0)) > 1e-2, "meanWaterLevel not added twice")
check(math.abs(ocean.Height - fusedScaled.y) > 1e-3, "sampleOcean did not pre-scale time (timeScale applied once)")

-- Velocity = fused velocity + currentVelocity exactly once.
local expectedVel = fusedRaw.velocity + current
check((ocean.Velocity - expectedVel).Magnitude <= 1e-5, "sampleOcean Velocity = fused velocity + currentVelocity once")
check((ocean.Velocity - (fusedRaw.velocity + current * 2.0)).Magnitude > 0.5, "currentVelocity not added twice")
local currentApplied = ocean.Velocity - fusedRaw.velocity
check(math.abs(currentApplied.Magnitude - current.Magnitude) <= 1e-5, "current modifies result by exactly |current|")
check((currentApplied - current).Magnitude <= 1e-5, "current modifies result by exactly current vector")

-- Normal / foam / compression parity with fused state.
check(ocean.Normal:Dot(fusedRaw.normal) >= 0.9999, "sampleOcean Normal parity")
check(near(ocean.Normal.Magnitude, 1.0, 1e-5), "sampleOcean Normal unit")
check(near(ocean.Breaking, fusedRaw.breaking, 1e-9), "sampleOcean Breaking parity")
check(near(ocean.BreakingPotential, fusedRaw.breaking, 1e-9), "sampleOcean BreakingPotential parity")
check(near(ocean.FoamMask, fusedRaw.foamMask, 1e-9), "sampleOcean FoamMask parity")
check(near(ocean.Compression, clamp01(1.0 - fusedRaw.jacobian), 1e-9), "sampleOcean Compression parity")

-- getWavePhase reflects single timeScale multiplication.
check(near(WaterSurfaceSampler.getWavePhase(rawT), rawT * scale, 1e-12), "getWavePhase applies timeScale once")
check(near(WaterSurfaceSampler.getWavePhase(rawT), rawT * crossing.config.timeScale, 1e-12), "getWavePhase matches waveSet timeScale")

-- Scratch reuse inside sampleOcean does not leak between points.
local posA = Vector3.new(-210.25, 0.0, -75.5)
local posB = Vector3.new(-88.75, 0.0, -160.25)
local sampleA = WaterSurfaceSampler.sampleOcean(posA, rawT)
local sampleBFirst = WaterSurfaceSampler.sampleOcean(posB, rawT)
local sampleBSecond = WaterSurfaceSampler.sampleOcean(posB, rawT)
check(near(sampleBFirst.Height, sampleBSecond.Height, 1e-12), "sampleOcean deterministic on repeated point")
check((sampleBFirst.Velocity - sampleBSecond.Velocity).Magnitude <= 1e-12, "sampleOcean velocity deterministic")
local fusedB2 = OceanWaves.getSurfaceState(crossing, posB.X, posB.Z, rawT, nil, fusedScratch)
check(near(sampleBFirst.Height, fusedB2.y + meanLevel, 1e-9), "internal scratch reuse preserves Height")
check((sampleBFirst.Velocity - (fusedB2.velocity + current)).Magnitude <= 1e-5, "internal scratch reuse preserves Velocity")
check(sampleA.Valid == true and sampleBFirst.Valid == true, "both reused samples valid")

-- 3. WaveDebug path still adds meanWaterLevel / currentVelocity once ----------
attrs.WaveDebugMode = "Flat"
local debugSample = WaterSurfaceSampler.sampleOcean(samplePos, rawT)
check(debugSample.Valid == true, "WaveDebug sample Valid")
check(near(debugSample.Height, meanLevel, 1e-9), "WaveDebug adds meanWaterLevel once")
check((debugSample.Velocity - current).Magnitude <= 1e-9, "WaveDebug adds currentVelocity once")
check(near(debugSample.Normal.Y, 1.0, 1e-9), "WaveDebug Normal +Y")
attrs.WaveDebugMode = nil
local afterDebug = WaterSurfaceSampler.sampleOcean(samplePos, rawT)
check(near(afterDebug.Height, ocean.Height, 1e-9), "sampler returns to fused ocean after WaveDebug off")

-- 4. Region blend / cave still sampling preserved -----------------------------
local cavePos = Vector3.new(-420.0, 0.0, 300.0)
local caveSample = WaterSurfaceSampler.sample(cavePos, rawT)
check(caveSample.Valid == true, "cave still Valid")
check(near(caveSample.Height, 0.0, 1e-12), "cave still Height ignores meanWaterLevel")
check(caveSample.Velocity.Magnitude <= 1e-12, "cave still Velocity ignores currentVelocity")
check(near(caveSample.Normal.Y, 1.0, 1e-12), "cave still Normal +Y")

local blendPos = Vector3.new(-420.0, 0.0, 260.0)
local alpha = WaterSurfaceSampler.getRegionBlend(blendPos)
check(near(alpha, 0.5, 1e-6), "blend point alpha 0.5")
local blendOcean = WaterSurfaceSampler.sampleOcean(blendPos, rawT)
local blendSample = WaterSurfaceSampler.sample(blendPos, rawT)
check(blendSample.Valid == true, "region blend Valid")
check(near(blendSample.Height, blendOcean.Height * alpha, 1e-9), "region blend Height uses fused ocean sample")
check((blendSample.Velocity - blendOcean.Velocity * alpha).Magnitude <= 1e-5, "region blend Velocity uses fused ocean sample")
check(near(blendSample.Breaking, blendOcean.Breaking * alpha, 1e-9), "region blend Breaking")
check(near(blendSample.FoamMask, blendOcean.FoamMask * alpha, 1e-9), "region blend FoamMask")

WaterSurfaceSampler.reset()

print(string.format(
	"test_surface_state_parity: %d points, max legacy parity err %.3e, %d passed, %d failed",
	#points, maxLegacyParityError, passed, failed
))
if failed > 0 then
	error(string.format("%d surface state parity checks failed", failed))
end
