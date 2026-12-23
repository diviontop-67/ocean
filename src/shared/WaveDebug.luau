--!nonstrict
--[[
WaveDebug - pure developer wave modes selected via
Workspace:GetAttribute("WaveDebugMode") (default nil / "Off"):

  Flat, SingleSine, SingleGerstner, CrossingTwoWaves, IrregularSpectrum,
  LargeSwell, RoughWindSea, ShallowZone

WaveDebug.sample(worldPos, time, waveSet, modeOverride?) returns the same
fields as WaterSurfaceSampler's ocean sample:
  { Height, Normal, Velocity, Breaking, BreakingPotential, FoamMask,
    Compression, Valid }

time is the shared RAW wave clock (workspace:GetServerTimeNow()); the
waveSet timeScale is applied exactly once here, matching OceanWaves.
"Off"/nil falls back to IrregularSpectrum when called directly; the sampler
only calls WaveDebug when WaveDebug.isActive() is true.

Modes are computed with a small pure Gerstner evaluator (deep water unless a
mode is explicitly shallow) so they work without touching the live renderer.
]]

local WaveDebug = {}

local PhysicsUnits = nil
local WaveMath = nil
do
	local function sibling(name)
		local ok, mod = pcall(function()
			if script ~= nil and script.Parent ~= nil then
				return require(script.Parent:WaitForChild(name, 2))
			end
			return require("./" .. name)
		end)
		if ok and type(mod) == "table" then
			return mod
		end
		return nil
	end
	PhysicsUnits = sibling("PhysicsUnits")
	WaveMath = sibling("WaveMath")
end
assert(PhysicsUnits ~= nil and WaveMath ~= nil, "WaveDebug requires PhysicsUnits and WaveMath")

local TWO_PI = 2.0 * math.pi
local G = PhysicsUnits.GravityStudsPerSecond2

local MODES = {
	"Flat",
	"SingleSine",
	"SingleGerstner",
	"CrossingTwoWaves",
	"IrregularSpectrum",
	"LargeSwell",
	"RoughWindSea",
	"ShallowZone",
}
local MODE_SET = {}
for i = 1, #MODES do
	MODE_SET[MODES[i]] = true
end

local function clamp(v, lo, hi)
	if v < lo then return lo elseif v > hi then return hi end
	return v
end

local function clamp01(v)
	if v < 0 then return 0 elseif v > 1 then return 1 end
	return v
end

local function resolveModeName(raw)
	if type(raw) ~= "string" then
		return "Off"
	end
	local lowered = string.lower(raw)
	if lowered == "" or lowered == "off" or lowered == "none" or lowered == "disabled" then
		return "Off"
	end
	for i = 1, #MODES do
		if string.lower(MODES[i]) == lowered then
			return MODES[i]
		end
	end
	return "Off"
end

function WaveDebug.listModes()
	local out = {}
	for i = 1, #MODES do
		out[i] = MODES[i]
	end
	return out
end

function WaveDebug.resolveMode(modeOverride)
	if modeOverride ~= nil then
		return resolveModeName(modeOverride)
	end
	if workspace ~= nil and type(workspace.GetAttribute) == "function" then
		local ok, value = pcall(function()
			return workspace:GetAttribute("WaveDebugMode")
		end)
		if ok then
			return resolveModeName(value)
		end
	end
	return "Off"
end

function WaveDebug.isActive(modeOverride)
	return WaveDebug.resolveMode(modeOverride) ~= "Off"
end

local function shallowShoalGain(k, depth, g)
	local deepGroup = 0.5 * math.sqrt(g / k)
	local kd = k * depth
	local c = math.sqrt((g / k) * math.tanh(kd))
	local n = 0.5 * (1.0 + (2.0 * kd) / math.max(math.sinh(2.0 * kd), 1.0e-9))
	local shallowGroup = c * n
	if shallowGroup <= 1.0e-6 then return 1.0 end
	return clamp(math.sqrt(deepGroup / shallowGroup), 0.8, 1.8)
end

-- Component helper for synthetic modes.
local function wave(lambda, amplitude, angle, phase, q, depth)
	local k = TWO_PI / lambda
	local omega = if depth ~= nil and depth > 0
		then WaveMath.FiniteDepthOmega(k, depth, G)
		else math.sqrt(G * k)
	local amp = amplitude
	if depth ~= nil and depth > 0 then
		amp *= shallowShoalGain(k, depth, G)
	end
	local dx, dz = math.cos(angle), math.sin(angle)
	return {
		key = "debug",
		k = k,
		dx = dx,
		dz = dz,
		omega = omega,
		omegaEff = omega,
		phase = phase,
		q = q or 0.0,
		amplitude = amp,
		steepness = (q or 0.0) * k * amp,
		packet = nil,
	}
end

local WIND = 0.47
local MODE_DEFS = {
	Flat = {},
	SingleSine = {
		wave(200.0, 2.0, WIND, 0.0, 0.0),
	},
	SingleGerstner = {
		wave(200.0, 2.0, WIND, 0.0, 0.45),
	},
	CrossingTwoWaves = {
		wave(200.0, 2.0, WIND, 0.3, 0.20),
		wave(110.0, 1.2, WIND + 1.0, 2.4, 0.25),
	},
	LargeSwell = {
		wave(240.0, 3.2, WIND, 0.0, 0.16),
		wave(60.0, 0.35, WIND + 0.4, 1.8, 0.20),
	},
	RoughWindSea = {
		wave(58.0, 2.0, WIND, 0.2, 0.55),
		wave(40.0, 1.4, WIND + 0.55, 1.1, 0.55),
		wave(30.0, 0.9, WIND - 0.65, 2.3, 0.55),
	},
	ShallowZone = {
		wave(120.0, 2.5, WIND, 0.1, 0.20, 10.0),
		wave(50.0, 0.8, WIND + 0.5, 2.0, 0.25, 10.0),
	},
}

local irregularCache = { waveSet = nil, version = nil, timeScale = 1.0, comps = nil }

local function getIrregularComps(waveSet)
	if waveSet == nil or waveSet._waves == nil then
		return nil, 1.0
	end
	local timeScale = (waveSet.config and tonumber(waveSet.config.timeScale)) or 1.0
	local version = waveSet._stateVersion or 0
	if irregularCache.waveSet == waveSet and irregularCache.version == version
		and irregularCache.timeScale == timeScale and irregularCache.comps ~= nil
	then
		return irregularCache.comps, timeScale
	end
	local comps = {}
	local waves = waveSet._waves
	for i = 1, #waves do
		local w = waves[i]
		local k = tonumber(w.wavenumber) or 0.0
		if k > 0 then
			local omega = tonumber(w.angularFrequency) or math.sqrt(G * k)
			local packet = w.packet
			comps[#comps + 1] = {
				key = w.Key,
				k = k,
				dx = w.directionX,
				dz = w.directionZ,
				omega = omega,
				omegaEff = omega * timeScale,
				phase = w.phase,
				q = w.Q or 0.0,
				wave = w,
				packet = if packet ~= nil then {
					s0 = packet.s0 or 0.0,
					u0 = packet.u0 or 0.0,
					groupSpeed = packet.groupSpeed or 0.0,
					invSA = 1.0 / math.max(packet.sigmaAlong or 230.0, 1.0),
					invSC = 1.0 / math.max(packet.sigmaCross or 150.0, 1.0),
					wrap = math.max(packet.wrapLength or 3200.0, 1.0),
					tRefScaled = (packet.referenceTime or 0.0) * timeScale,
				} else nil,
			}
		end
	end
	irregularCache.waveSet = waveSet
	irregularCache.version = version
	irregularCache.timeScale = timeScale
	irregularCache.comps = comps
	return comps, timeScale
end

local function packetEnvelope(packet, dx, dz, px, pz, tScaled)
	local s = dx * px + dz * pz
	local u = -dz * px + dx * pz
	local rel = (s - packet.s0 - packet.groupSpeed * (tScaled - packet.tRefScaled)) / packet.wrap
	rel -= math.floor(rel)
	local sRel = (rel - 0.5) * packet.wrap
	local a = sRel * packet.invSA
	local b = (u - packet.u0) * packet.invSC
	local d2 = a * a + b * b
	if d2 > 12.0 then
		return 0.0
	end
	return math.exp(-d2)
end

local function evaluate(px, pz, tScaled, comps, timeScale)
	local dispX, dispZ, height = 0.0, 0.0, 0.0
	local xx, xz, zx, zz = 1.0, 0.0, 0.0, 1.0
	local yx, yz = 0.0, 0.0
	local vx, vy, vz = 0.0, 0.0, 0.0
	for i = 1, #comps do
		local c = comps[i]
		local amp = c.amplitude
		local steep = c.steepness
		if c.wave ~= nil then
			amp = c.wave.amplitude or 0.0
			steep = c.wave.steepness or 0.0
		end
		if amp > 1.0e-9 or math.abs(steep) > 1.0e-9 then
			local env = 1.0
			if c.packet ~= nil then
				env = packetEnvelope(c.packet, c.dx, c.dz, px, pz, tScaled)
				amp *= env
				steep *= env
			end
			local k = c.k
			local theta = k * (c.dx * px + c.dz * pz) - c.omegaEff * tScaled + c.phase
			local s = math.sin(theta)
			local cs = math.cos(theta)
			local horizontal = steep / k
			dispX += horizontal * c.dx * cs
			dispZ += horizontal * c.dz * cs
			height += amp * s
			local sinned = steep * s
			xx -= sinned * c.dx * c.dx
			xz -= sinned * c.dx * c.dz
			zx -= sinned * c.dx * c.dz
			zz -= sinned * c.dz * c.dz
			local ampKcos = amp * k * cs
			yx += ampKcos * c.dx
			yz += ampKcos * c.dz
			local omegaEff = c.omegaEff
			if c.wave ~= nil then
				omegaEff = c.omega * timeScale
			end
			local hOmegaSin = horizontal * omegaEff * s
			vx += c.dx * hOmegaSin
			vz += c.dz * hOmegaSin
			vy -= amp * omegaEff * cs
		end
	end
	return dispX, dispZ, height, yx, yz, xx, xz, zx, zz, vx, vy, vz
end

-- Pure Eulerian sample (4 fixed-point horizontal inversion passes + final eval).
function WaveDebug.sample(worldPos, time, waveSet, modeOverride, out)
	local mode = WaveDebug.resolveMode(modeOverride)
	if mode == "Off" or mode == nil then
		mode = "IrregularSpectrum"
	end
	local result = out or {}
	local wx = worldPos.X
	local wz = worldPos.Z
	local rawTime = if type(time) == "number" then time else 0.0

	if mode == "Flat" then
		result.Height = 0.0
		result.Normal = Vector3.new(0.0, 1.0, 0.0)
		result.Velocity = Vector3.new(0.0, 0.0, 0.0)
		result.Breaking = 0.0
		result.BreakingPotential = 0.0
		result.FoamMask = 0.0
		result.Compression = 0.0
		result.Valid = true
		return result
	end

	local comps, timeScale
	if mode == "IrregularSpectrum" then
		comps, timeScale = getIrregularComps(waveSet)
		if comps == nil or #comps == 0 then
			comps = MODE_DEFS.LargeSwell
			timeScale = 1.0
		end
	else
		comps = MODE_DEFS[mode] or MODE_DEFS.LargeSwell
		timeScale = 1.0
	end
	local tScaled = rawTime * timeScale

	local px, pz = wx, wz
	local dx, dz = 0.0, 0.0
	for _ = 1, 4 do
		dx, dz = evaluate(px, pz, tScaled, comps, timeScale)
		px = wx - dx
		pz = wz - dz
	end
	local _, _, height, yx, yz, xx, xz, zx, zz, vx, vy, vz =
		evaluate(px, pz, tScaled, comps, timeScale)

	local dPdx = Vector3.new(xx, yx, zx)
	local dPdz = Vector3.new(xz, yz, zz)
	local normal = dPdz:Cross(dPdx)
	if normal.Magnitude > 1.0e-5 then
		normal = normal.Unit
	else
		normal = Vector3.new(0.0, 1.0, 0.0)
	end
	local jacobian = xx * zz - xz * zx
	local compression = clamp01(1.0 - jacobian)
	local foamThreshold = 0.64
	local foamFalloff = 0.28
	local foamMultiplier = 1.0
	if waveSet ~= nil and waveSet.config ~= nil then
		foamThreshold = tonumber(waveSet.config.foamThreshold) or foamThreshold
		foamFalloff = tonumber(waveSet.config.foamFalloff) or foamFalloff
		foamMultiplier = tonumber(waveSet.config.foamMultiplier) or 1.0
	end
	local foamSource = WaveMath.FoamFromCompression(compression, foamThreshold, foamFalloff)
	local foamMask = clamp01(foamSource * foamMultiplier)

	result.Height = height
	result.Normal = normal
	result.Velocity = Vector3.new(vx, vy, vz)
	result.Breaking = foamSource
	result.BreakingPotential = foamSource
	result.FoamMask = foamMask
	result.Compression = compression
	result.Valid = true
	return result
end

return WaveDebug
