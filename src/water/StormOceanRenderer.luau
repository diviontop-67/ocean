--!nonstrict
--[[
StormOceanRenderer (v6 adaptive per-frame snapshot renderer)

- One continuous warped-grid EditableMesh (+/-1000 studs). Desktop 24x24
  (625 verts / 1,152 tris); mobile 20x20 (441 verts / 800 tris).
- Full finite-difference vertex frames: tangentX/tangentZ from base-grid
  neighbour displacements -> normal = tangentZ:Cross(tangentX) and exact
  Jacobian (negative J preserved for foam, non-finite -> flat +Y).
- Time-based cadence accumulators (TargetUvHz=13, TargetShadeHz=10, capped
  catch-up; lightning refresh remains immediate). Geometry budget unchanged.
- Live cave still-pool exclusion mask (Workspace.Tunnel/WaterChannel/StillSurface,
  fallback PlungePool) removes ocean triangles intersecting the pool rectangle
  + margin; rebuilt only on recenter or pool CFrame/Size change.
- Snapshot/simulation timestamps + measured diagnostics published to
  Workspace.PoolDebug (NearMs, UpdateMs, GeoChunkMs, GeoSnapshotMs, ShadeMs,
  UvMs, ShadeHz, UvHz, SnapshotHz, SnapshotFrames, SnapshotTime,
  SnapshotCommitTime, SimulationSampleTime, SnapshotLeadMs, OceanHoleFaces,
  OceanFaceCount, CavePoolFound, CaveMaskVersion, ActiveStageProfile,
  OceanLookActive).
- Weather-stage vertex shading: Workspace.StormWeatherStage resolves through
  StormOceanVisualProfiles (Rev3 Section 37 five-stage palettes, aliases) and
  blends the existing 4-band ramp/foam LUTs in place over ~1 s on the existing
  shade cadence. Lighting:GetSunDirection() is the cached key light.
  setLook(lookId) applies StormOceanLookProfiles style scalars/multipliers and
  forces a shade refresh; neither path rebuilds the mesh or changes waves.
- Visual ring policy: the live surface stays one OceanNear EditableMesh.
  prepareWaveArrays applies the shared OceanVisualSampling 4..6-sample
  anti-aliasing fade (plus the ring hard wavelength floor) so short chop and
  micro detail live in the PBR normal map instead of aliasing triangles.
  Near/mid/far ring descriptors (config.VisualRings) are evaluated against the
  active wave bank and published as diagnostics (ring counts, effective
  components, filtered wavelengths, visibility, cadence, spacing).
- Canonical local identity: getWaveIdentity/applyOceanIdentity/setPreset build
  wave sets with the replicated OceanWaveSeed/Epoch/PresetRevision/
  ConfigVersion snapshot (never a client authority); StormWaveSet.debugHash is
  published as OceanWaveDebugHash for parity checks.
- Reflections: physical Schlick Fresnel (OceanOpticsMath) + roughness glitter
  from the active sea state + a bounded local lightning reflection pulse driven
  by StormLightningFlash/SheetFlash/BoltFlash/BoltDir. Lighting/weather/sky
  remain owned by their existing owners.
- The shared StormWaveSet provides a 20-component partitioned spectrum (long
  swell/cross swell/wind sea/short chop/micro detail) with 3 rare packet
  trains. Visual geometry evaluates the filtered visual spectrum; shallow-band
  vertices use OceanWaves.sampleInto for exact shoaling/dispersion.
- Smoothness / continuity design:
  * Geometry is evaluated wave-outer (only displacement x/z/y per component)
    into a staging snapshot.  Normally ALL chunks are evaluated and committed
    in the same rendered frame (full per-frame motion, no stepping).  Only when
    the measured full snapshot exceeds the frame budget (high refresh rates)
    does it adaptively spread over 2+ frames, always committing one consistent
    snapshot so no vertex mixes times.
  * Vertex colours update in 8 slices, with the number of slices per frame
    chosen from the measured per-slice cost and remaining frame budget (all 8
    per frame when affordable; at least 2 so a full cycle finishes quickly).
    The old low-FPS throttling is gone - low FPS has a bigger frame budget.
  * UV scroll is a dedicated full-table pass every rendered frame using
    precomputed rotated base UVs, so SurfaceAppearance detail scrolls smoothly
    instead of jumping with the colour slices.
  * Foam is a persistent per-vertex field (Jacobian compression + steep crest
    breaking; 5 s decay) remapped when the grid recenters.
  * SurfaceAppearance supplies restrained PBR detail; dielectric non-metal.
]]

local AssetService = game:GetService("AssetService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local OceanRenderer = {}
OceanRenderer.__index = OceanRenderer

local STAGE_BLEND_SECONDS = 1.0
local STAGE_POLL_INTERVAL = 0.1
local SUN_REFRESH_SECONDS = 0.5
local DEFAULT_LOOK_ID = "NorthAtlanticV6"
local DEFAULT_STAGE = "FullStorm"
local BASE_UV_ANGLE = math.rad(-14.04)
local LOOK_BLEND_SECONDS = 1.2

local PALETTE_COLOR_KEYS = {
	"Band0Dark", "Band0Light",
	"Band1Dark", "Band1Light",
	"Band2Dark", "Band2Light",
	"Band3Dark", "Band3Light",
	"FoamShadow", "FoamBody", "FoamBright",
	"Specular", "Fresnel",
}

local STAGE_ALIAS_FALLBACK = {
	lull = "Lull",
	calm = "Lull",
	stormbuilding = "StormBuilding",
	building = "StormBuilding",
	fullstorm = "FullStorm",
	storm = "FullStorm",
	overcast = "FullStorm",
	pocket = "FullStorm",
	visibilitypocket = "FullStorm",
	squall = "Squall",
	heavysquall = "Squall",
	heavyrain = "Squall",
	extreme = "Squall",
	extremeevent = "Squall",
	eyerelief = "EyeRelief",
	eye = "EyeRelief",
}

local REGION_FALLBACK_POSITION = Vector3.new(-420, 0, 270)
local REGION_FALLBACK_LOOK = Vector3.new(0, 0, -1)
local REGION_TRANSITION_LENGTH = 20.0
local REGION_CAVE_WATER_Y = 0.0

local function resolveSamplerModule(options)
	if options ~= nil and options.waterSurfaceSampler ~= nil then
		return options.waterSurfaceSampler
	end
	if script ~= nil and script.Parent ~= nil then
		local ok, mod = pcall(function()
			return require(script.Parent:WaitForChild("WaterSurfaceSampler", 2))
		end)
		if ok and type(mod) == "table" then
			return mod
		end
	end
	return nil
end

local function ensureRevealVisualFolder()
	if Workspace == nil then
		return nil
	end
	local reveal = Workspace:FindFirstChild("WorldRevealVisuals")
	if reveal == nil then
		reveal = Instance.new("Folder")
		reveal.Name = "WorldRevealVisuals"
		reveal.Parent = Workspace
	end
	local exterior = reveal:FindFirstChild("ExteriorOceanVisual")
	if exterior == nil then
		exterior = Instance.new("Folder")
		exterior.Name = "ExteriorOceanVisual"
		exterior.Parent = reveal
	end
	return exterior
end

local GEO_CHUNKS = 4
local SHADE_SLICES = 8
local FRAME_BUDGET_SHARE = 0.45
local MAX_FRAME_BUDGET_MS = 6.5
local MIN_FRAME_BUDGET_MS = 3.5

-- Time-based refresh cadence (replaces frame-counter modulo cadence).
local TARGET_UV_HZ = 13
local TARGET_SHADE_HZ = 10
local CADENCE_MAX_CATCH_UP = 2
local CAVE_POOL_MARGIN = 4.0
local POOL_SEARCH_INTERVAL = 0.5
local DIAG_PUBLISH_INTERVAL = 0.1
local DEFAULT_DIAG_ATTRS = {
	"NearMs", "UpdateMs", "GeoChunkMs", "GeoSnapshotMs", "ShadeMs", "UvMs",
	"ShadeHz", "UvHz", "SnapshotHz", "SnapshotFrames", "SnapshotTime",
	"SnapshotCommitTime", "SimulationSampleTime", "SnapshotLeadMs",
	"OceanHoleFaces", "OceanFaceCount", "CavePoolFound", "CaveMaskVersion",
	"GridCells", "GridCellSizeNominal", "GridCenterSpacing",
	"ActiveStageProfile", "OceanLookActive",
	"OceanRingCount", "OceanRingPlanCount", "OceanEffectiveWaves",
	"OceanFilterMinWavelength", "OceanRingVisibility", "OceanRingCadenceHz",
	"OceanRingSummary", "OceanWaveIdentityHash", "OceanWaveDebugHash",
	"OceanLightningPulse",
}

OceanRenderer.TargetUvHz = TARGET_UV_HZ
OceanRenderer.TargetShadeHz = TARGET_SHADE_HZ
OceanRenderer.CadenceMaxCatchUp = CADENCE_MAX_CATCH_UP
OceanRenderer.CAVE_POOL_MARGIN = CAVE_POOL_MARGIN

local function loadSharedModule(name, fallbackPath)
	if script ~= nil and script.Parent ~= nil then
		local ok, mod = pcall(function()
			return require(script.Parent:WaitForChild(name, 2))
		end)
		if ok and type(mod) == "table" then
			return mod
		end
	end
	local ok, mod = pcall(function()
		return require(fallbackPath)
	end)
	if ok and type(mod) == "table" then
		return mod
	end
	return nil
end

local VisualSampling = loadSharedModule("OceanVisualSampling", "../shared/OceanVisualSampling")
local OceanOptics = loadSharedModule("OceanOpticsMath", "../shared/OceanOpticsMath")

local FALLBACK_F0 = ((1.333 - 1.0) / (1.333 + 1.0)) ^ 2

local function smooth01Local(x)
	if type(x) ~= "number" or x ~= x then
		return 0
	end
	if x <= 0 then
		return 0
	elseif x >= 1 then
		return 1
	end
	return x * x * (3 - 2 * x)
end

local function fallbackFresnel(cosTheta)
	if type(cosTheta) ~= "number" or cosTheta ~= cosTheta then
		return FALLBACK_F0
	end
	local c = math.clamp(cosTheta, 0, 1)
	local oneMinus = 1 - c
	return math.clamp(FALLBACK_F0 + (1 - FALLBACK_F0) * oneMinus ^ 5, 0, 1)
end

local function fallbackGlitterScalar(nx, ny, nz, vx, vy, vz, lx, ly, lz, roughness, intensity)
	local nx2, ny2, nz2 = nx, ny, nz
	local nm = math.sqrt(nx2 * nx2 + ny2 * ny2 + nz2 * nz2)
	local vm = math.sqrt(vx * vx + vy * vy + vz * vz)
	local lm = math.sqrt(lx * lx + ly * ly + lz * lz)
	if nm <= 1e-9 or vm <= 1e-9 or lm <= 1e-9 then
		return 0
	end
	nx2, ny2, nz2 = nx2 / nm, ny2 / nm, nz2 / nm
	local vnx, vny, vnz = vx / vm, vy / vm, vz / vm
	local lnx, lny, lnz = lx / lm, ly / lm, lz / lm
	local sx, sy, sz = vnx + lnx, vny + lny, vnz + lnz
	local sm = math.sqrt(sx * sx + sy * sy + sz * sz)
	if sm <= 1e-9 then
		return 0
	end
	local ndh = math.clamp((nx2 * sx + ny2 * sy + nz2 * sz) / sm, 0, 1)
	local ndl = math.clamp(nx2 * lnx + ny2 * lny + nz2 * lnz, 0, 1)
	local ndv = math.clamp(nx2 * vnx + ny2 * vny + nz2 * vnz, 0, 1)
	if ndh <= 0 or ndl <= 0 or ndv <= 0 then
		return 0
	end
	local r = math.clamp(if type(roughness) == "number" and roughness == roughness then roughness else 0.5, 0.02, 1)
	local alpha = r * r
	local exponent = math.clamp((2.0 / (alpha * alpha)) - 2.0, 1.0, 4096.0)
	local lobe = ndh ^ exponent
	local fresnel = fallbackFresnel(ndv)
	local i = math.clamp(if type(intensity) == "number" and intensity == intensity then intensity else 1, 0, 1e6)
	return math.clamp(lobe * ndl * (0.35 + 0.65 * fresnel) * i, 0, 1)
end

local function finiteNumber(value, fallback)
	if type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge then
		return value
	end
	return fallback
end

--- Pure visual ring policy descriptors (near/mid/far filter bands).
function OceanRenderer.visualRingSpecs(config, mobile)
	local vr = if type(config) == "table" then config.VisualRings else nil
	local defaultMin = if vr ~= nil then finiteNumber(vr.MinSamples, 4.0) else 4.0
	local defaultFull = if vr ~= nil then finiteNumber(vr.FullSamples, 6.0) else 6.0
	local out = {}
	if vr ~= nil and type(vr.Rings) == "table" then
		for i = 1, #vr.Rings do
			local r = vr.Rings[i]
			local cells = finiteNumber(r.cells, 28)
			local size = finiteNumber(r.size, 2000)
			if mobile and r.name == "OceanNear" and type(config.MobileLODs) == "table" and config.MobileLODs[1] ~= nil then
				cells = finiteNumber(config.MobileLODs[1].cells, cells)
				size = finiteNumber(config.MobileLODs[1].size, size)
			end
			out[#out + 1] = {
				name = tostring(r.name or ("Ring" .. i)),
				cells = cells,
				size = size,
				spacing = finiteNumber(r.spacing, 0),
				holeCells = finiteNumber(r.holeCells, 0),
				filterWavelength = finiteNumber(r.filterWavelength, 0),
				minSamples = finiteNumber(r.minSamples, defaultMin),
				fullSamples = finiteNumber(r.fullSamples, defaultFull),
				cadenceHz = finiteNumber(r.cadenceHz, 60),
				visible = r.visible == true,
			}
		end
	elseif type(config) == "table" then
		local lods = if mobile and type(config.MobileLODs) == "table" then config.MobileLODs else config.LODs
		for i = 1, #(lods or {}) do
			local spec = lods[i]
			out[#out + 1] = {
				name = tostring(spec.name or ("Ring" .. i)),
				cells = finiteNumber(spec.cells, 28),
				size = finiteNumber(spec.size, 2000),
				holeCells = finiteNumber(spec.holeCells, 0),
				filterWavelength = finiteNumber(spec.filterWavelength, 0),
				minSamples = defaultMin,
				fullSamples = defaultFull,
				cadenceHz = 60,
				visible = true,
			}
		end
	end
	return out
end

--- Geometry anti-aliasing weight for one wave component on a ring/filter band.
-- Applies the hard minimum wavelength floor first, then the shared
-- OceanVisualSampling.geometryWeight fade (4..6 samples by default).
function OceanRenderer.visualFilterWeight(component, ringCfg)
	if type(component) ~= "table" or type(ringCfg) ~= "table" then
		return 0
	end
	local wavelength = finiteNumber(component.wavelength or component.Wavelength, 0)
	local amplitude = finiteNumber(component.amplitude or component.BaseAmplitude or 1, 0)
	if wavelength <= 0 or math.abs(amplitude) <= 1.0e-6 then
		return 0
	end
	local hard = finiteNumber(ringCfg.filterWavelength or ringCfg.hardFilterWavelength, 0)
	if hard > 0 and wavelength < hard then
		return 0
	end
	if ringCfg.useGeometryWeight == false then
		return 1
	end
	local spacing = finiteNumber(ringCfg.spacing, 0)
	if spacing <= 0 then
		local cells = finiteNumber(ringCfg.cells, 0)
		local size = finiteNumber(ringCfg.size, 0)
		if cells > 0 and size > 0 then
			spacing = size / cells
		end
	end
	if spacing <= 0 then
		return 1
	end
	local minS = finiteNumber(ringCfg.minSamples, 4.0)
	local fullS = finiteNumber(ringCfg.fullSamples, 6.0)
	if VisualSampling ~= nil and type(VisualSampling.geometryWeight) == "function" then
		return VisualSampling.geometryWeight(wavelength, spacing, minS, fullS)
	end
	local samples = wavelength / math.max(spacing, 1e-3)
	local span = math.max(fullS - minS, 1e-3)
	return smooth01Local((samples - minS) / span)
end

--- Evaluate a visual ring's filtered component diagnostics against a wave list.
function OceanRenderer.evaluateVisualRing(waves, ringCfg)
	ringCfg = if type(ringCfg) == "table" then ringCfg else {}
	local cells = finiteNumber(ringCfg.cells, 0)
	local size = finiteNumber(ringCfg.size, 0)
	local spacing = finiteNumber(ringCfg.spacing, if cells > 0 and size > 0 then size / cells else 0)
	local total, effective, waveCount = 0, 0, 0
	local weightSum, maxWeight, keptEnergy, totalEnergy = 0.0, 0.0, 0.0, 0.0
	local filteredWavelength = nil
	local minIncludedWavelength = nil
	local list = if type(waves) == "table" then waves else {}
	for i = 1, #list do
		local w = list[i]
		total += 1
		local amp = finiteNumber(w.amplitude, 0)
		local weight = OceanRenderer.visualFilterWeight(w, {
			filterWavelength = ringCfg.filterWavelength,
			useGeometryWeight = ringCfg.useGeometryWeight,
			spacing = spacing,
			minSamples = ringCfg.minSamples,
			fullSamples = ringCfg.fullSamples,
		})
		local energy = amp * amp
		totalEnergy += energy
		keptEnergy += energy * weight * weight
		weightSum += weight
		if weight > maxWeight then maxWeight = weight end
		if weight > 0.05 then
			effective += 1
			waveCount += 1
			local wl = finiteNumber(w.wavelength, 0)
			if wl > 0 and (filteredWavelength == nil or wl < filteredWavelength) then
				filteredWavelength = wl
			end
		end
		if weight > 0 then
			local wl = finiteNumber(w.wavelength, 0)
			if wl > 0 and (minIncludedWavelength == nil or wl < minIncludedWavelength) then
				minIncludedWavelength = wl
			end
		end
	end
	return {
		name = tostring(ringCfg.name or "OceanRing"),
		cells = cells,
		size = size,
		spacing = spacing,
		minSamples = finiteNumber(ringCfg.minSamples, 4),
		fullSamples = finiteNumber(ringCfg.fullSamples, 6),
		filterWavelength = finiteNumber(ringCfg.filterWavelength, 0),
		filterMinWavelength = filteredWavelength or 0,
		minIncludedWavelength = minIncludedWavelength or 0,
		cadenceHz = finiteNumber(ringCfg.cadenceHz, 60),
		visible = ringCfg.visible == true,
		totalComponents = total,
		effectiveComponents = effective,
		waveCount = waveCount,
		maxWeight = maxWeight,
		meanWeight = if total > 0 then weightSum / total else 0,
		energyFraction = if totalEnergy > 1.0e-12 then keptEnergy / totalEnergy else 0,
	}
end

--- Describe the near/mid/far visual ring plan, optionally evaluating active waves.
function OceanRenderer.describeVisualRings(config, mobile, waves)
	local specs = OceanRenderer.visualRingSpecs(config, mobile)
	local out = {}
	for i = 1, #specs do
		out[i] = OceanRenderer.evaluateVisualRing(waves, specs[i])
		out[i].cadenceHz = specs[i].cadenceHz
		out[i].visible = specs[i].visible
	end
	return out
end

--- Physical Schlick Fresnel with a bounded art-directed strength/height blend.
-- physicalBlend 0 keeps the legacy cubic grazing highlight, 1 uses Schlick.
function OceanRenderer.fresnelReflectionScalar(cosTheta, strength, heightNorm, physicalBlend)
	local c = math.clamp(finiteNumber(cosTheta, 0), 0, 1)
	local s = math.clamp(finiteNumber(strength, 0.1), 0, 2)
	local hn = math.clamp(finiteNumber(heightNorm, 0.5), 0, 1)
	local physical = if OceanOptics ~= nil and type(OceanOptics.fresnelSchlick) == "function"
		then OceanOptics.fresnelSchlick(c)
		else fallbackFresnel(c)
	local legacy = (1 - c) ^ 3
	local blend = math.clamp(finiteNumber(physicalBlend, 1.0), 0, 1)
	local curve = legacy + (physical - legacy) * blend
	return math.clamp(curve * s * (0.45 + 0.55 * hn), 0, 1)
end

--- Roughness-controlled glitter weight (scalar hot-path form, no allocations).
function OceanRenderer.glitterWeightScalar(nx, ny, nz, vx, vy, vz, lx, ly, lz, roughness, intensity)
	return fallbackGlitterScalar(nx, ny, nz, vx, vy, vz, lx, ly, lz, roughness, intensity)
end

--- Vector wrapper for tests/tools: returns bounded specular glitter [0, cap].
-- Uses the shared OceanOpticsMath.glitterWeight when available.
function OceanRenderer.glitterResponse(normal, viewDir, lightDir, roughness, intensity, strength, cap)
	if typeof(normal) ~= "Vector3" or typeof(viewDir) ~= "Vector3" or typeof(lightDir) ~= "Vector3" then
		return 0
	end
	local w
	if OceanOptics ~= nil and type(OceanOptics.glitterWeight) == "function" then
		local ok, value = pcall(OceanOptics.glitterWeight, normal, viewDir, lightDir, roughness, intensity)
		if ok and type(value) == "number" and value == value then
			w = math.clamp(value, 0, 1)
		end
	end
	if w == nil then
		w = OceanRenderer.glitterWeightScalar(
			normal.X, normal.Y, normal.Z,
			viewDir.X, viewDir.Y, viewDir.Z,
			lightDir.X, lightDir.Y, lightDir.Z,
			roughness, intensity
		)
	end
	local s = math.clamp(finiteNumber(strength, 0.16), 0, 1)
	local c = math.clamp(finiteNumber(cap, 0.2), 0, 1)
	return math.clamp(w * s, 0, c)
end

--- Lightning reflection pulse envelope: immediate attack, exponential tail.
function OceanRenderer.lightningPulse(previous, flash, dt, decaySeconds)
	local prev = math.max(finiteNumber(previous, 0), 0)
	local cur = math.clamp(finiteNumber(flash, 0), 0, 1.25)
	if cur >= prev then
		return cur
	end
	local step = finiteNumber(dt, 0)
	if step <= 0 then
		return prev
	end
	local decay = math.max(finiteNumber(decaySeconds, 0.38), 0.01)
	return prev * math.exp(-step / decay)
end

--- Bounded local illumination lane around a lightning event direction.
-- The strike is approximated near cam + dir * range; returns 0..1 falloff.
function OceanRenderer.lightningLocalGain(wx, wz, camX, camZ, dirX, dirZ, range, sigma)
	wx = finiteNumber(wx, 0)
	wz = finiteNumber(wz, 0)
	camX = finiteNumber(camX, 0)
	camZ = finiteNumber(camZ, 0)
	dirX = finiteNumber(dirX, 0)
	dirZ = finiteNumber(dirZ, 0)
	local mag = math.sqrt(dirX * dirX + dirZ * dirZ)
	if mag <= 1e-6 then
		return 0
	end
	local dx, dz = dirX / mag, dirZ / mag
	local r = math.clamp(finiteNumber(range, 420), 20, 2000)
	local s = math.clamp(finiteNumber(sigma, r * 0.45), 10, 2000)
	local cx, cz = camX + dx * r, camZ + dz * r
	local ox, oz = wx - cx, wz - cz
	local d2 = ox * ox + oz * oz
	return math.exp(-d2 / (s * s))
end

--- Normalize authoritative ocean identity inputs into a canonical local record.
function OceanRenderer.normalizeWaveIdentity(ocean, defaults)
	local base = if type(defaults) == "table" then defaults else {}
	local src = if type(ocean) == "table" then ocean else {}
	local function num(keys, fallback)
		for i = 1, #keys do
			local v = src[keys[i]]
			if type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge then
				return v
			end
		end
		return finiteNumber(fallback, 0)
	end
	local seed = math.floor(num({ "Seed", "seed" }, base.Seed or base.seed or 74021))
	local epoch = num({ "Epoch", "epoch", "ReferenceTime", "referenceTime" }, base.Epoch or base.epoch or 0)
	if epoch < 0 then
		epoch = 0
	end
	local preset = base.Preset or base.preset or "stormy"
	for _, key in ipairs({ "Preset", "preset", "PresetName", "presetName", "StormOceanPresetName" }) do
		local v = src[key]
		if type(v) == "string" and v ~= "" then
			preset = v
			break
		end
	end
	local presetRevision = math.max(0, math.floor(num({ "PresetRevision", "presetRevision" }, base.PresetRevision or base.presetRevision or 0)))
	local configVersion = math.max(1, math.floor(num({ "ConfigVersion", "configVersion" }, base.ConfigVersion or base.configVersion or 1)))
	local h = 2166136261.0
	local function mix(v)
		local n = math.floor(math.abs(finiteNumber(v, 0)) * 10000 + 0.5) % 4294967296.0
		h = (h * 16777619.0 + n) % 4294967296.0
	end
	mix(seed)
	mix(epoch)
	mix(presetRevision)
	mix(configVersion)
	for i = 1, #preset do
		h = (h * 16777619.0 + string.byte(preset, i)) % 4294967296.0
	end
	return {
		Seed = seed,
		Epoch = epoch,
		Preset = preset,
		PresetRevision = presetRevision,
		ConfigVersion = configVersion,
		IdentityHash = string.format("%08x", math.floor(h) % 4294967296),
	}
end

-- Capped time-based cadence accumulator.  `accum` counts fractional intervals
-- (seconds * targetHz).  Returns newAccum, due, steps where steps is capped at
-- maxCatchUp so a long frame/lag spike can never trigger unbounded refreshes.
function OceanRenderer.stepCadence(accum, dt, targetHz, maxCatchUp)
	accum = finiteNumber(accum, 0)
	if accum < 0 then accum = 0 end
	dt = finiteNumber(dt, 0)
	if dt < 0 then dt = 0 end
	targetHz = finiteNumber(targetHz, 0)
	if targetHz <= 0 then
		return accum, false, 0
	end
	local cap = math.max(1, math.floor(finiteNumber(maxCatchUp, CADENCE_MAX_CATCH_UP)))
	accum += dt * targetHz
	local steps = 0
	local eps = 1.0e-9
	while accum >= 1 - eps and steps < cap do
		accum -= 1
		steps += 1
		if accum < 0 and accum > -eps then
			accum = 0
		end
	end
	if accum >= 1 - eps then
		-- Drop excess catch-up (we perform at most one refresh per frame anyway).
		accum = 0
	end
	return accum, steps > 0, steps
end

-- Full finite-difference vertex frame from the Gerstner displacement
-- derivatives (all w.r.t. base XZ coordinates):
--   tangentX = (1 + dXdx, yx, dZdx)
--   tangentZ = (dXdz, yz, 1 + dZdz)
--   normal   = tangentZ:Cross(tangentX) unit, else +Y
--   jac      = (1 + dXdx)(1 + dZdz) - dXdz*dZdx
-- Negative J is returned unclamped (crests compress/fold); non-finite inputs
-- sanitize to a flat +Y frame so no NaN can reach the mesh.
function OceanRenderer.computeVertexFrame(dXdx, yx, dZdx, dXdz, yz, dZdz)
	dXdx = finiteNumber(dXdx, 0)
	yx = finiteNumber(yx, 0)
	dZdx = finiteNumber(dZdx, 0)
	dXdz = finiteNumber(dXdz, 0)
	yz = finiteNumber(yz, 0)
	dZdz = finiteNumber(dZdz, 0)
	local txx, txy, txz = 1 + dXdx, yx, dZdx
	local tzx, tzy, tzz = dXdz, yz, 1 + dZdz
	-- tangentZ x tangentX
	local nx = tzy * txz - tzz * txy
	local ny = tzz * txx - tzx * txz
	local nz = tzx * txy - tzy * txx
	local jac = txx * tzz - tzx * txz
	local len2 = nx * nx + ny * ny + nz * nz
	if len2 > 1.0e-20 and len2 == len2 and len2 < math.huge then
		local invLen = 1 / math.sqrt(len2)
		local ux, uy, uz = nx * invLen, ny * invLen, nz * invLen
		if ux == ux and uy == uy and uz == uz then
			return ux, uy, uz, jac
		end
	end
	return 0, 1, 0, jac
end

-- 2D separating-axis test: triangle (ax,az)-(bx,bz)-(cx,cz) vs the centred
-- rectangle [-hx,hx] x [-hz,hz].  Touching counts as intersecting; this is a
-- full edge/vertex test (never a centroid-only approximation).
function OceanRenderer.triangleIntersectsRect(ax, az, bx, bz, cx, cz, hx, hz)
	hx = math.max(finiteNumber(hx, 0), 0)
	hz = math.max(finiteNumber(hz, 0), 0)
	if (ax ~= ax or az ~= az or bx ~= bx or bz ~= bz or cx ~= cx or cz ~= cz) then
		return false
	end
	local minX = math.min(ax, bx, cx)
	local maxX = math.max(ax, bx, cx)
	local minZ = math.min(az, bz, cz)
	local maxZ = math.max(az, bz, cz)
	if maxX < -hx or minX > hx or maxZ < -hz or minZ > hz then
		return false
	end
	local function separated(x1, z1, x2, z2, x3, z3)
		local nx = z2 - z1
		local nz = -(x2 - x1)
		local p1 = nx * x1 + nz * z1
		local p2 = nx * x2 + nz * z2
		local p3 = nx * x3 + nz * z3
		local tMin = math.min(p1, p2, p3)
		local tMax = math.max(p1, p2, p3)
		local extent = hx * math.abs(nx) + hz * math.abs(nz)
		return tMax < -extent or tMin > extent
	end
	if separated(ax, az, bx, bz, cx, cz) then return false end
	if separated(bx, bz, cx, cz, ax, az) then return false end
	if separated(cx, cz, ax, az, bx, bz) then return false end
	return true
end

local function resolveSeaStateController(config, options)
	if options ~= nil and options.seaStateController ~= nil then
		return options.seaStateController
	end
	if config ~= nil and config.SeaStateController ~= nil then
		return config.SeaStateController
	end
	if script ~= nil and script.Parent ~= nil then
		local ok, mod = pcall(function()
			return require(script.Parent:WaitForChild("SeaStateController", 2))
		end)
		if ok and type(mod) == "table" then
			return mod
		end
	end
	return nil
end

local function resolveVisualProfilesModule(config, options)
	if options ~= nil and options.visualProfiles ~= nil then
		return options.visualProfiles
	end
	if config ~= nil and config.VisualProfiles ~= nil then
		return config.VisualProfiles
	end
	if script ~= nil and script.Parent ~= nil then
		local ok, mod = pcall(function()
			local child = script.Parent:FindFirstChild("StormOceanVisualProfiles")
			if child == nil then
				return nil
			end
			return require(child)
		end)
		if ok and type(mod) == "table" then
			return mod
		end
	end
	return nil
end

-- Look profile module is created by the look-shipping track; resolve it
-- lazily and guard every call so a missing module never breaks the renderer.
local function resolveLookProfilesModule(options)
	if options ~= nil and options.lookProfiles ~= nil then
		return options.lookProfiles
	end
	if script ~= nil and script.Parent ~= nil then
		local ok, mod = pcall(function()
			local child = script.Parent:FindFirstChild("StormOceanLookProfiles")
			if child == nil then
				return nil
			end
			return require(child)
		end)
		if ok and type(mod) == "table" then
			return mod
		end
	end
	local ok, mod = pcall(function()
		local replicated = game:GetService("ReplicatedStorage")
		if replicated == nil or type(replicated.FindFirstChild) ~= "function" then
			return nil
		end
		local child = replicated:FindFirstChild("StormOceanLookProfiles", true)
		if child == nil then
			return nil
		end
		return require(child)
	end)
	if ok and type(mod) == "table" then
		return mod
	end
	return nil
end

local floor = math.floor
local sin = math.sin
local cos = math.cos
local sqrt = math.sqrt
local exp = math.exp
local abs = math.abs

local function clamp01(x)
	if x < 0 then return 0 elseif x > 1 then return 1 end
	return x
end

local function smooth01(x)
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end

local function normalizePalette(value)
	if type(value) ~= "table" then
		return nil
	end
	if value.Band0Dark ~= nil and value.FoamBright ~= nil then
		return value
	end
	if type(value.Palette) == "table" then
		return value.Palette
	end
	return nil
end

local function copyPalette(palette)
	local out = {}
	for i = 1, #PALETTE_COLOR_KEYS do
		local key = PALETTE_COLOR_KEYS[i]
		out[key] = palette[key]
	end
	return out
end

local function blendPaletteFallback(a, b, t)
	local out = {}
	for i = 1, #PALETTE_COLOR_KEYS do
		local key = PALETTE_COLOR_KEYS[i]
		local ca, cb = a[key], b[key]
		if ca ~= nil and cb ~= nil then
			out[key] = ca:Lerp(cb, t)
		else
			out[key] = ca or cb
		end
	end
	return out
end

-- Look profile helpers. The look module may expose its profile fields at the
-- top level or under a nested renderer/settings table, so scalar lookup is
-- tolerant while still deterministic.
local function lookNumber(profile, keys)
	if type(profile) ~= "table" then
		return nil
	end
	local sources = {
		profile,
		profile.Renderer,
		profile.Scalars,
		profile.Settings,
		profile.Material,
		profile.Params,
		profile.Parameters,
		profile.Specular,
		profile.Foam,
		profile.UV,
		profile.Uv,
	}
	for s = 1, #sources do
		local src = sources[s]
		if type(src) == "table" then
			for k = 1, #keys do
				local v = src[keys[k]]
				if type(v) == "number" and v == v then
					return v
				end
			end
		end
	end
	return nil
end

local function srgbToLinear(c)
	if c <= 0.04045 then
		return c / 12.92
	end
	return ((c + 0.055) / 1.055) ^ 2.4
end

local function linearToSrgb(c)
	if c <= 0.0 then
		return 0.0
	elseif c >= 1.0 then
		return 1.0
	elseif c <= 0.0031308 then
		return c * 12.92
	end
	return 1.055 * (c ^ (1 / 2.4)) - 0.055
end

local function isColorLike(value)
	return (type(value) == "table" or type(value) == "userdata")
		and type(value.R) == "number" and type(value.G) == "number" and type(value.B) == "number"
end

local function linearToByte(linear)
	local srgb = linearToSrgb(math.clamp(linear, 0, 1))
	local byte = math.floor(srgb * 255 + 0.5)
	if byte < 1 then
		byte = 1
	elseif byte > 255 then
		byte = 255
	end
	return byte
end

-- Linear-space multiplier + capped tint blend matching the look profile
-- contract (quantized 0..255, non-black floor 1, identity keeps exact bytes).
local function transformColorLinear(color, multiplier, blend, tint)
	if not isColorLike(color) then
		return color
	end
	local m = if type(multiplier) == "number" and multiplier == multiplier then multiplier else 1
	local t = if type(blend) == "number" and blend == blend then clamp01(blend) else 0
	if m == 1 and t <= 0 then
		return color
	end
	local r = srgbToLinear(color.R) * m
	local g = srgbToLinear(color.G) * m
	local b = srgbToLinear(color.B) * m
	if t > 0 and isColorLike(tint) then
		local tr, tg, tb = srgbToLinear(tint.R), srgbToLinear(tint.G), srgbToLinear(tint.B)
		r += (tr - r) * t
		g += (tg - g) * t
		b += (tb - b) * t
	end
	return Color3.fromRGB(linearToByte(r), linearToByte(g), linearToByte(b))
end

local function applyLookPaletteFallback(profile, basePalette)
	local out = copyPalette(basePalette)
	if type(profile) ~= "table" then
		return out
	end
	local mults = profile.BandMultipliers or profile.BandGain or profile.BandGains
	local blends = profile.BandBlends
	local tint = profile.BandTint
	for band = 0, 3 do
		local m = 1
		local bl = 0
		if type(mults) == "table" then
			local v = mults["Band" .. band] or mults["band" .. band]
			if type(v) == "number" then m = v end
		elseif type(mults) == "number" then
			m = mults
		end
		if type(blends) == "table" then
			local v = blends["Band" .. band] or blends["band" .. band]
			if type(v) == "number" then bl = v end
		end
		local dark = "Band" .. band .. "Dark"
		local light = "Band" .. band .. "Light"
		out[dark] = transformColorLinear(out[dark], m, bl, tint)
		out[light] = transformColorLinear(out[light], m, bl, tint)
	end
	local specBlend = profile.SpecularReferenceBlend
	if isColorLike(profile.SpecularReference) and type(specBlend) == "number" then
		out.Specular = transformColorLinear(out.Specular, 1, specBlend, profile.SpecularReference)
	end
	local fresBlend = profile.FresnelReferenceBlend
	if isColorLike(profile.FresnelReference) and type(fresBlend) == "number" then
		out.Fresnel = transformColorLinear(out.Fresnel, 1, fresBlend, profile.FresnelReference)
	end
	return out
end

local function paletteUnchanged(a, b)
	for i = 1, #PALETTE_COLOR_KEYS do
		local key = PALETTE_COLOR_KEYS[i]
		if a[key] ~= b[key] then
			return false
		end
	end
	return true
end

local function isIdentityLook(profile)
	if type(profile) ~= "table" then
		return true
	end
	local mults = profile.BandMultipliers
	if type(mults) == "table" then
		for band = 0, 3 do
			local m = mults["Band" .. band] or mults["band" .. band]
			if type(m) == "number" and math.abs(m - 1) > 1e-6 then
				return false
			end
		end
	end
	local blends = profile.BandBlends
	if type(blends) == "table" then
		for band = 0, 3 do
			local v = blends["Band" .. band] or blends["band" .. band]
			if type(v) == "number" and v > 1e-6 then
				return false
			end
		end
	end
	if (type(profile.SpecularReferenceBlend) == "number" and profile.SpecularReferenceBlend > 1e-6)
		or (type(profile.FresnelReferenceBlend) == "number" and profile.FresnelReferenceBlend > 1e-6) then
		return false
	end
	return true
end

local function applyLookToStagePalette(lookModule, lookProfile, lookId, basePalette)
	if lookModule ~= nil and type(lookModule.applyLookToStagePalette) == "function" then
		local calls = {
			function() return lookModule.applyLookToStagePalette(basePalette, lookId) end,
			function() return lookModule.applyLookToStagePalette(basePalette, lookProfile) end,
			function() return lookModule.applyLookToStagePalette(lookProfile, basePalette) end,
			function() return lookModule.applyLookToStagePalette(lookId, basePalette) end,
		}
		for i = 1, #calls do
			local ok, out = pcall(calls[i])
			if ok then
				local normalized = normalizePalette(out)
				if normalized ~= nil then
					-- Guard against a look module returning the input palette
					-- untouched for a non-identity look: fall back to our own
					-- linear-space multipliers/tints instead of silently
					-- dropping the style layer.
					if not (paletteUnchanged(normalized, basePalette) and not isIdentityLook(lookProfile)) then
						return normalized
					end
				end
			end
		end
	end
	return applyLookPaletteFallback(lookProfile, basePalette)
end

local function resolveLookProfile(lookModule, lookId)
	if lookModule == nil or type(lookId) ~= "string" then
		return nil
	end
	if type(lookModule.resolveLook) == "function" then
		local ok, resolved = pcall(lookModule.resolveLook, lookId)
		if ok and type(resolved) == "table" then
			return resolved
		elseif ok and type(resolved) == "string" then
			lookId = resolved
		end
	end
	local containers = { lookModule.Looks, lookModule.Profiles, lookModule.LookProfiles }
	for i = 1, #containers do
		local container = containers[i]
		if type(container) == "table" and type(container[lookId]) == "table" then
			return container[lookId]
		end
	end
	if type(lookModule[lookId]) == "table" then
		return lookModule[lookId]
	end
	return nil
end

local function buildRampLUT(config, steps)
	local lut = table.create(steps)
	local bands = config.RampBands
	local th = config.RampThresholds
	for i = 1, steps do
		local t = (i - 1) / (steps - 1)
		local bandIndex = 1
		if t >= th[3] then
			bandIndex = 4
		elseif t >= th[2] then
			bandIndex = 3
		elseif t >= th[1] then
			bandIndex = 2
		end
		local band = bands[bandIndex]
		local lo = if bandIndex == 1 then 0 else th[bandIndex - 1]
		local hi = if bandIndex == 4 then 1 else th[bandIndex]
		local f = clamp01((t - lo) / math.max(hi - lo, 1e-6))
		lut[i] = band[1]:Lerp(band[2], f)
	end
	return lut
end

-- Refresh the existing 4-band ramp LUT in place from a palette table.
-- Reuses the allocated LUT table (no mesh rebuild, no new table per vertex).
local function writeRampLUTFromPalette(lut, thresholds, palette, steps)
	if palette == nil then
		return
	end
	local th = thresholds
	local b0d, b0l = palette.Band0Dark, palette.Band0Light
	local b1d, b1l = palette.Band1Dark, palette.Band1Light
	local b2d, b2l = palette.Band2Dark, palette.Band2Light
	local b3d, b3l = palette.Band3Dark, palette.Band3Light
	for i = 1, steps do
		local t = (i - 1) / (steps - 1)
		local bandIndex = 1
		if t >= th[3] then
			bandIndex = 4
		elseif t >= th[2] then
			bandIndex = 3
		elseif t >= th[1] then
			bandIndex = 2
		end
		local lo = if bandIndex == 1 then 0 else th[bandIndex - 1]
		local hi = if bandIndex == 4 then 1 else th[bandIndex]
		local f = clamp01((t - lo) / math.max(hi - lo, 1e-6))
		local dark, light
		if bandIndex == 1 then
			dark, light = b0d, b0l
		elseif bandIndex == 2 then
			dark, light = b1d, b1l
		elseif bandIndex == 3 then
			dark, light = b2d, b2l
		else
			dark, light = b3d, b3l
		end
		if dark ~= nil and light ~= nil then
			lut[i] = dark:Lerp(light, f)
		end
	end
end

local function writeFoamLUT(lut, palette, steps)
	if palette == nil then
		return
	end
	local shadow = palette.FoamShadow or palette.MintPale or palette.FoamWhite
	local body = palette.FoamBody or palette.FoamWhite
	local bright = palette.FoamBright or palette.FoamWhite
	if shadow == nil or body == nil or bright == nil then
		return
	end
	for i = 1, steps do
		local f = (i - 1) / (steps - 1)
		local c
		if f < 0.55 then
			c = shadow:Lerp(body, f / 0.55)
		else
			c = body:Lerp(bright, (f - 0.55) / 0.45)
		end
		lut[i] = c
	end
end

local function buildFoamLUT(palette, steps)
	local lut = table.create(steps)
	writeFoamLUT(lut, palette, steps)
	return lut
end

local function sliceArray(src, a, b)
	local out = table.create(b - a + 1)
	for i = a, b do
		out[i - a + 1] = src[i]
	end
	return out
end

local function prepareWaveArrays(OceanWaves, lod, waveSet, filterWavelength, filterCfg)
	local list = OceanWaves.listWaves(waveSet)
	local kdx, kdz, amp, hdx, hdz = {}, {}, {}, {}, {}
	local omegaScaled, phase = {}, {}
	local weights = table.create(#list, 1)
	local count = 0
	local totalA = 0
	local packetTotalA = 0
	local cfg = waveSet.config
	local timeScale = cfg.timeScale
	local waveFilter = if filterWavelength ~= nil then filterWavelength else (cfg.FilterWavelength or 0)
	local useFilter = filterCfg ~= nil and filterCfg.useGeometryWeight ~= false
	local ringCfg = if filterCfg ~= nil then filterCfg else {
		filterWavelength = waveFilter,
		useGeometryWeight = false,
	}

	local pk = {
		count = 0,
		dx = {}, dz = {}, tough = {},
		amp = {}, steep = {}, hdx = {}, hdz = {},
		kdx = {}, kdz = {}, omegaScaled = {}, phase = {},
		s0 = {}, u0 = {}, cg = {}, invSA = {}, invSC = {},
		wrap = {}, tRefScaled = {}, constS = {}, constU = {},
		md = {}, mr = {}, mp = {},
	}

	for i = 1, #list do
		local w = list[i]
		local weight = 1.0
		if waveFilter > 0 and w.wavelength < waveFilter then
			weight = 0
		end
		if weight > 0 and useFilter then
			weight = OceanRenderer.visualFilterWeight(w, ringCfg)
		end
		weights[i] = weight
		local use = weight > 1.0e-4 and w.amplitude * weight > 1.0e-6 and w.steepness * weight > 0
		if use then
			local k = w.wavenumber
			local dx, dz = w.directionX, w.directionZ
			local a, st = w.amplitude * weight, w.steepness * weight
			local horiz = st / k
			if w.packet ~= nil then
				local n = pk.count + 1
				local p = w.packet
				pk.count = n
				pk.dx[n], pk.dz[n] = dx, dz
				pk.amp[n] = a
				pk.hdx[n], pk.hdz[n] = horiz * dx, horiz * dz
				pk.kdx[n], pk.kdz[n] = k * dx, k * dz
				pk.omegaScaled[n] = w.angularFrequency * timeScale
				pk.phase[n] = w.phase + (w.phaseCorrection or 0)
				pk.s0[n], pk.u0[n] = p.s0, p.u0
				pk.cg[n] = p.groupSpeed
				pk.invSA[n] = 1.0 / math.max(p.sigmaAlong, 1.0)
				pk.invSC[n] = 1.0 / math.max(p.sigmaCross, 1.0)
				pk.wrap[n] = math.max(p.wrapLength, 1.0)
				pk.tRefScaled[n] = (p.referenceTime or 0.0) * timeScale
				pk.constS[n], pk.constU[n] = 0.0, 0.0
				pk.md[n] = tonumber(p.modDepth) or 0.0
				pk.mr[n] = tonumber(p.modRate) or 0.0
				pk.mp[n] = tonumber(p.modPhase) or 0.0
				packetTotalA += abs(a)
			else
				count += 1
				kdx[count] = k * dx
				kdz[count] = k * dz
				amp[count] = a
				hdx[count] = horiz * dx
				hdz[count] = horiz * dz
				omegaScaled[count] = w.angularFrequency * timeScale
				phase[count] = w.phase + (w.phaseCorrection or 0)
				totalA += abs(a)
			end
		end
	end

	lod.waves = waveSet
	lod.waveCount = count
	lod.pk = pk
	lod.componentWeights = weights
	lod.kdx, lod.kdz, lod.amp, lod.hdx, lod.hdz = kdx, kdz, amp, hdx, hdz
	lod.omegaScaled, lod.phase = omegaScaled, phase
	lod.originPhase = table.create(count, 0)
	lod.totalAmp = math.max(totalA + packetTotalA, 0.001)
	lod.baseTotalAmp = math.max(totalA, 0.001)
	lod.invHeightScale = 1 / (lod.baseTotalAmp * 0.55)
	lod.sourceFoamThreshold = cfg.foamThreshold
	lod.sourceFoamFalloff = math.max(cfg.foamFalloff, 1.0e-4)
	lod.timeScale = timeScale
	lod.spectrumHs = waveSet.spectrumHs or 0
end

local function gridCellOrigin(camValue, cellSize)
	return floor(camValue / cellSize + 0.5) * cellSize
end

local function warpParams(alpha)
	local w1 = math.clamp(alpha or 0, 0.01, 0.9)
	local rest = 1 - w1
	return w1, rest * 0.40, rest * 0.60
end

local function warpEval(u, w1, w3, w5)
	local u2 = u * u
	return w1 * u + w3 * u * u2 + w5 * u2 * u2 * u
end

local function warpDeriv(u, w1, w3, w5)
	local u2 = u * u
	return w1 + 3 * w3 * u2 + 5 * w5 * u2 * u2
end

local function invertWarpLocal(val, half, warpAlpha, cells)
	local w1, w3, w5 = warpParams(warpAlpha)
	local span = math.max(half, 1e-6)
	local target = math.max(-1.0, math.min(1.0, val / span))
	local u = target
	for _ = 1, 8 do
		local f = warpEval(u, w1, w3, w5) - target
		local df = warpDeriv(u, w1, w3, w5)
		if df < 1e-4 then df = 1e-4 end
		u -= f / df
		if math.abs(f) < 1e-7 then break end
	end
	if u < -1 then u = -1 elseif u > 1 then u = 1 end
	return (u + 1) * 0.5 * cells
end

function OceanRenderer.new(OceanWaves, config, options)
	options = options or {}
	local self = setmetatable({}, OceanRenderer)
	self.OceanWaves = OceanWaves
	self.Config = config
	self.StormWaveSet = options.stormWaveSet or require(script.Parent:WaitForChild("StormWaveSet"))
	self.PresetName = config.WavePreset or "stormy"
	self.Reflections = if type(config.Reflections) == "table" then config.Reflections else {}
	self.VisualRingsCfg = if type(config.VisualRings) == "table" then config.VisualRings else {}
	self.VisualRingPlan = OceanRenderer.visualRingSpecs(config, options.mobile == true)
	self.RingDiagnostics = {}
	self._lightningPulse = 0
	self._lightningBoltDirX = 0
	self._lightningBoltDirZ = -1
	self._identityAccum = 0
	self._applyingIdentity = false
	-- Canonical local wave identity.  Prefer replicated snapshot attributes from
	-- the server OceanStateProvider; fall back to config/current preset.
	local initialIdentity = OceanRenderer.normalizeWaveIdentity(nil, {
		Seed = config.Seed or 74021,
		Epoch = Workspace:GetServerTimeNow(),
		Preset = self.PresetName,
		PresetRevision = 0,
		ConfigVersion = 1,
	})
	local attrIdentity = {}
	if Workspace ~= nil and type(Workspace.GetAttribute) == "function" then
		local okAttrs = pcall(function()
			attrIdentity = {
				Seed = Workspace:GetAttribute("OceanWaveSeed"),
				Epoch = Workspace:GetAttribute("OceanWaveEpoch"),
				Preset = Workspace:GetAttribute("StormOceanPresetName"),
				PresetRevision = Workspace:GetAttribute("OceanPresetRevision"),
				ConfigVersion = Workspace:GetAttribute("OceanConfigVersion"),
			}
		end)
		if okAttrs then
			initialIdentity = OceanRenderer.normalizeWaveIdentity(attrIdentity, initialIdentity)
		end
	end
	self.WaveIdentity = initialIdentity
	self.PresetName = initialIdentity.Preset
	local presetCfg = config.PresetOverrides and config.PresetOverrides[self.PresetName]
	self.PresetMaxFoam = (presetCfg and presetCfg.maxFoamOpacity) or config.MaxFoamOpacity
	self.Folder = nil
	self.LODs = {}
	self.Connections = {}
	self.Running = false
	self.FrameCounter = 0
	self.Mobile = options.mobile == true
	self.WaterSurfaceSampler = resolveSamplerModule(options)
	self.Region = {
		Position = REGION_FALLBACK_POSITION,
		Look = REGION_FALLBACK_LOOK,
		Transition = tonumber(config.RegionTransitionLength) or REGION_TRANSITION_LENGTH,
		CaveWaterY = tonumber(config.RegionCaveWaterY) or REGION_CAVE_WATER_Y,
		FromPart = false,
	}
	self.VisualFolder = nil
	self.LastUpdateMs = 0
	self.SmoothedUpdateMs = 0
	self.SmoothedFps = 60
	self.TotalVertices = 0
	self.TotalTriangles = 0
	self.RampLUT = buildRampLUT(config, 256)
	self.FoamLUT = buildFoamLUT(config.Palette, 16)
	self.OverlayTemplate = options.overlayAppearanceTemplate
	self.LookTemplates = if type(options.lookAppearanceTemplates) == "table" then options.lookAppearanceTemplates else nil
	self._lookTemplateRequested = nil
	self._lookTemplateApplied = nil
	self._lookTemplateMissing = false
	self._lookTemplateFallback = false
	self._lookTemplateInstance = nil
	self._lookTemplateMaps = {}
	self.DisplayEpoch = Workspace:GetServerTimeNow()
	self.OriginX = 0
	self.OriginZ = 0
	self.OriginSnap = config.OriginSnapSize or 50
	self.SharedRecenter = config.SharedRecenterRadius or 75
	self.KeyX = config.KeyLightDirection.X
	self.KeyY = config.KeyLightDirection.Y
	self.KeyZ = config.KeyLightDirection.Z
	self.SpecPower = config.SpecularPower or 64
	self.SpecStrength = config.SpecularStrength or 0.08
	self.SpecThreshold = config.SpecularThreshold or 0.58
	self.FresnelStrength = config.FresnelStrength or 0.16
	-- Far-ocean atmospheric blend: dissolves the outer grid boundary into the
	-- storm haze so the sea and sky share one swallowed horizon instead of a
	-- hard bright waterline.
	self.HorizonHazeStart = config.HorizonHazeStart or 360
	self.HorizonHazeEnd = config.HorizonHazeEnd or 980
	self.HorizonHazeStrength = config.HorizonHazeStrength or 0.88
	self.HorizonHazeColor = config.HorizonHazeColor or Color3.fromRGB(58, 72, 88)
	self.FoamBoost = options.foamBoost or 1.0
	self.FoamDecay = config.FoamDecaySeconds or 5.0
	self.FoamRimThreshold = config.FoamRimThreshold or 0.68
	self.FoamRimWidth = config.FoamRimWidth or 0.40
	self.FoamNoiseAmount = config.FoamNoiseAmount or 0.36
	self.MaxFoamOpacity = self.PresetMaxFoam
	-- Renderer owns a shallow copy so look profile UV settings never mutate
	-- the shared StormOceanConfig.CausticOverlay baseline.
	self.CausticCfg = table.clone(config.CausticOverlay or {})
	self.CausticLines = table.clone(config.CausticLines or {})
	self._causticLineUpdateClock = -math.huge
	self.SeaStateController = resolveSeaStateController(config, options)
	self.StateFoam = 1.0
	self.StateBreakThreshold = 0.74
	self.StateSteepness = 0.0
	self._stateDirty = false
	self._lastStatePublish = 0
	self.DebugFoam = true
	self.DebugOverlays = true
	self.DebugFoamField = true
	self.DebugWaveGeometry = true
	self.DebugObstacleInteraction = true
	self.DebugSpecular = true
	self.Paused = false
	self._lastFlash = 0
	-- Cave exclusion mask state (live StillSurface pool; see _updateCavePool).
	local regionPoolCfg = config.OceanRegion
	self.CavePoolMargin = tonumber(config.CavePoolMargin)
		or (if regionPoolCfg ~= nil then tonumber(regionPoolCfg.CavePoolMargin) else nil)
		or CAVE_POOL_MARGIN
	self.CavePoolPart = nil
	self.CavePoolCFrame = nil
	self.CavePoolSize = nil
	self.CavePoolFound = false
	self.CaveMaskVersion = 0
	self._poolSearchAccum = POOL_SEARCH_INTERVAL
	-- Time-based refresh cadence accumulators + measured diagnostics.
	self.UvAccum = 0
	self.ShadeAccum = 0
	self.ShadeHz = 0
	self.UvHz = 0
	self.SnapshotHz = 0
	self._diagAccum = 0
	self._lastDiagPublish = 0
	local wa = config.WindDirection or (math.pi * 0.5)
	self.WindAngleRad = wa
	self.UVAngleOffsetDeg = 0
	local uvRot = BASE_UV_ANGLE - wa
	self.UVRC, self.UVRS = math.cos(uvRot), math.sin(uvRot)
	self.WindX, self.WindZ = math.cos(wa), math.sin(wa)
	local wa2, wa3 = wa + 0.62, wa - 0.55
	self.ChopX2, self.ChopZ2 = math.cos(wa2), math.sin(wa2)
	self.ChopX3, self.ChopZ3 = math.cos(wa3), math.sin(wa3)
	self._windAppliedAngle = wa
	self._windTargetAngle = nil

	-- Weather-stage palettes + look profile state (visual only; wave physics
	-- and the shared base config are never mutated).
	self.VisualProfiles = resolveVisualProfilesModule(config, options)
	self.FallbackPalette = normalizePalette(config.Palette) or config.Palette
	self.StageBlendSeconds = math.max(0.05, tonumber(config.StagePaletteBlendSeconds) or STAGE_BLEND_SECONDS)
	self.ActiveStageProfile = DEFAULT_STAGE
	self.StageTargetName = DEFAULT_STAGE
	self.StageFromName = DEFAULT_STAGE
	self.StageToName = DEFAULT_STAGE
	self.StageFromPalette = self.FallbackPalette
	self.StageToPalette = self.FallbackPalette
	self.StageBlend = 1
	self._paletteDirty = true
	self.ActiveLookId = tostring(options.lookId or DEFAULT_LOOK_ID)
	self.LookId = self.ActiveLookId
	self.LookProfile = nil
	self.LookProfiles = resolveLookProfilesModule(options)
	self._lookProfilesMissing = self.LookProfiles == nil
	-- Resolve the pre-authored SurfaceAppearance template for the active look.
	-- Map properties are configured in Studio (TT_OceanLooks) and never
	-- rewritten at runtime; missing templates fall back to V6 appearance.
	if self.LookProfiles ~= nil then
		local initialProfile = resolveLookProfile(self.LookProfiles, self.ActiveLookId)
		if initialProfile == nil then
			self.ActiveLookId = DEFAULT_LOOK_ID
			self.LookId = DEFAULT_LOOK_ID
			initialProfile = resolveLookProfile(self.LookProfiles, DEFAULT_LOOK_ID)
		end
		if initialProfile ~= nil then
			local canonicalId = initialProfile.Id or initialProfile.Key or self.ActiveLookId
			self.ActiveLookId = tostring(canonicalId)
			self.LookId = self.ActiveLookId
			self.LookProfile = initialProfile
			self:_applyLookScalars(initialProfile)
			self:_refreshUVBasis()
		end
	end
	self:_resolveLookTemplate(self.ActiveLookId)
	self._sunAccum = 0
	self._stagePollAccum = 0
	self._sunInterval = math.max(0.1, tonumber(config.SunDirectionRefreshSeconds) or SUN_REFRESH_SECONDS)
	-- Use the live sun as the key light, falling back to the art-directed
	-- config vector when Lighting returns no usable direction.
	local kd = config.KeyLightDirection or Vector3.new(-0.42, 0.50, -0.76)
	local km = sqrt(kd.X * kd.X + kd.Y * kd.Y + kd.Z * kd.Z)
	if km > 1e-6 then
		self.KeyX, self.KeyY, self.KeyZ = kd.X / km, kd.Y / km, kd.Z / km
	end
	self:_refreshSunDirection()
	self:_setStage(config.VisualStageDefault or DEFAULT_STAGE, true)
	self:_refreshPaletteLUTs()
	return self
end

-- ---------------------------------------------------------------------------
-- Weather-stage palette + look profile integration (visual-only)
-- ---------------------------------------------------------------------------
local function normalizeStageFallback(name)
	if type(name) ~= "string" then
		return DEFAULT_STAGE
	end
	local key = string.gsub(string.lower(name), "[%s_%-]", "")
	return STAGE_ALIAS_FALLBACK[key] or DEFAULT_STAGE
end

function OceanRenderer:_resolveStageName(name)
	local vp = self.VisualProfiles
	if vp ~= nil and type(vp.resolveStage) == "function" then
		local ok, resolved = pcall(vp.resolveStage, name)
		if ok and type(resolved) == "string" and resolved ~= "" then
			return resolved
		end
	end
	return normalizeStageFallback(name)
end

function OceanRenderer:_getStagePalette(stageName)
	local vp = self.VisualProfiles
	if vp ~= nil then
		if type(vp.getPalette) == "function" then
			local ok, palette = pcall(vp.getPalette, stageName)
			if ok then
				local normalized = normalizePalette(palette)
				if normalized ~= nil then
					return normalized
				end
			end
		end
		if type(vp.getProfile) == "function" then
			local ok, profile = pcall(vp.getProfile, stageName)
			if ok then
				local normalized = normalizePalette(profile)
				if normalized ~= nil then
					return normalized
				end
			end
		end
	end
	return self.FallbackPalette or self.Config.Palette
end

function OceanRenderer:_blendStagePalettes(a, b, t)
	if t <= 0 then
		return a
	elseif t >= 1 then
		return b
	end
	local vp = self.VisualProfiles
	if vp ~= nil then
		if type(vp.blendPalettes) == "function" then
			local ok, out = pcall(vp.blendPalettes, a, b, t)
			if ok then
				local normalized = normalizePalette(out)
				if normalized ~= nil then
					return normalized
				end
			end
		end
		if type(vp.blendProfiles) == "function" then
			local ok, out = pcall(vp.blendProfiles, a, b, t)
			if ok then
				local normalized = normalizePalette(out)
				if normalized ~= nil then
					return normalized
				end
			end
		end
	end
	return blendPaletteFallback(a, b, t)
end

-- Begin or complete a weather stage transition. `immediate` is used for the
-- initial stage read; live changes ease over StageBlendSeconds (~1 s) and are
-- sampled on the existing shade cadence.
function OceanRenderer:_setStage(stageName, immediate)
	local resolved = self:_resolveStageName(stageName)
	if immediate then
		local target = self:_getStagePalette(resolved)
		self.StageFromName = resolved
		self.StageToName = resolved
		self.StageFromPalette = target
		self.StageToPalette = target
		self.StageBlend = 1
	else
		if resolved == self.StageTargetName and self.StageToName == resolved then
			return false
		end
		local current = self.StageToPalette
		if self.StageBlend < 1 then
			current = self:_blendStagePalettes(self.StageFromPalette, self.StageToPalette, smooth01(self.StageBlend))
		end
		self.StageFromName = self.StageToName or resolved
		self.StageFromPalette = current
		self.StageToName = resolved
		self.StageToPalette = self:_getStagePalette(resolved)
		self.StageBlend = 0
	end
	self.StageTargetName = resolved
	self.ActiveStageProfile = resolved
	self._paletteDirty = true
	return true
end

function OceanRenderer:_advanceStageBlend(dt)
	if self.StageBlend >= 1 then
		return false
	end
	local step = math.max(finiteNumber(dt, 0), 0) / self.StageBlendSeconds
	self.StageBlend = math.min(1, self.StageBlend + step)
	if self.StageBlend >= 1 then
		self.StageFromPalette = self.StageToPalette
		self.StageFromName = self.StageToName
	end
	self._paletteDirty = true
	return true
end

-- Rebuild the existing 4-band ramp LUT and foam LUT from the current blended
-- weather palette composed with the active look multipliers.
function OceanRenderer:_refreshPaletteLUTs()
	local raw
	if self.StageBlend >= 1 then
		raw = self.StageToPalette
	else
		raw = self:_blendStagePalettes(self.StageFromPalette, self.StageToPalette, smooth01(self.StageBlend))
	end
	if raw == nil then
		raw = self.FallbackPalette or self.Config.Palette
	end
	self.StageCurrentRawPalette = raw
	local effective = raw
	if self._lookBlend ~= nil then
		local b = self._lookBlend
		local fromProfile = b.FromProfile or self.LookProfile
		local toProfile = b.ToProfile or self.LookProfile
		local fromId = if type(fromProfile) == "table" then (fromProfile.Id or fromProfile.Key or "NorthAtlanticV6") else "NorthAtlanticV6"
		local toId = if type(toProfile) == "table" then (toProfile.Id or toProfile.Key or self.LookId) else self.LookId
		local fromEff = applyLookToStagePalette(self.LookProfiles, fromProfile, fromId, raw) or raw
		local toEff = applyLookToStagePalette(self.LookProfiles, toProfile, toId, raw) or raw
		effective = blendPaletteFallback(fromEff, toEff, smooth01(b.Alpha or 0))
	elseif self.LookProfile ~= nil then
		effective = applyLookToStagePalette(self.LookProfiles, self.LookProfile, self.LookId, raw)
		if effective == nil then
			effective = raw
		end
	end
	self.ActivePalette = effective
	writeRampLUTFromPalette(self.RampLUT, self.Config.RampThresholds, effective, 256)
	writeFoamLUT(self.FoamLUT, effective, 16)
	self._paletteDirty = false
end

function OceanRenderer:_refreshSunDirection()
	local ok, dir = pcall(function()
		return Lighting:GetSunDirection()
	end)
	if ok and dir ~= nil then
		local ok2, x, y, z = pcall(function()
			return dir.X, dir.Y, dir.Z
		end)
		if ok2 and type(x) == "number" and type(y) == "number" and type(z) == "number" then
			local mag = sqrt(x * x + y * y + z * z)
			if mag > 1e-4 and mag < math.huge then
				self.KeyX, self.KeyY, self.KeyZ = x / mag, y / mag, z / mag
				return true
			end
		end
	end
	return false
end

function OceanRenderer:_refreshUVBasis()
	local wa = self.WindAngleRad or 0
	local offset = math.rad(finiteNumber(self.UVAngleOffsetDeg, 0))
	local uvRot = BASE_UV_ANGLE + offset - wa
	self.UVRC, self.UVRS = math.cos(uvRot), math.sin(uvRot)
end

local function wrapAngleDelta(delta)
	local d = finiteNumber(delta, 0)
	while d > math.pi do
		d -= math.pi * 2
	end
	while d < -math.pi do
		d += math.pi * 2
	end
	return d
end

function OceanRenderer:_applyWindAngle(angle, rebuildUV)
	local wa = finiteNumber(angle, self.WindAngleRad or 0)
	self.WindAngleRad = wa
	self.WindX, self.WindZ = cos(wa), sin(wa)
	local wa2, wa3 = wa + 0.62, wa - 0.55
	self.ChopX2, self.ChopZ2 = cos(wa2), sin(wa2)
	self.ChopX3, self.ChopZ3 = cos(wa3), sin(wa3)
	self:_refreshUVBasis()
	if rebuildUV then
		local uvrc, uvrs = self.UVRC, self.UVRS
		local uvScale = 1 / ((self.CausticCfg and self.CausticCfg.TilePeriod) or 70)
		for i = 1, #self.LODs do
			local lod = self.LODs[i]
			local baseU, baseV = lod.baseU, lod.baseV
			if baseU ~= nil and baseV ~= nil and lod.vertCount ~= nil then
				local ox, oz = lod.originX, lod.originZ
				local baseX, baseZ = lod.baseX, lod.baseZ
				local uvJX, uvJZ = lod.uvJX, lod.uvJZ
				for j = 1, lod.vertCount do
					local wx = ox + baseX[j]
					local wz = oz + baseZ[j]
					baseU[j] = (wx * uvrc - wz * uvrs) * uvScale + uvJX[j]
					baseV[j] = (wx * uvrs + wz * uvrc) * uvScale + uvJZ[j]
				end
			end
		end
		self._windAppliedAngle = wa
	end
end

-- Live wind heading for detail UV rotation / wind-aligned shading. Called from
-- the existing client weather snapshot when GlobalWind heading changes; visual
-- only (never mutates StormWaveSet physics phases).
function OceanRenderer:setWindDirection(direction, immediate)
	if typeof(direction) ~= "Vector3" then
		return false
	end
	local h = Vector3.new(direction.X, 0, direction.Z)
	if h.Magnitude < 1e-4 or h.X ~= h.X or h.Z ~= h.Z then
		return false
	end
	local angle = math.atan2(h.Z, h.X)
	self._windTargetAngle = angle
	if immediate == true or not self.Running then
		self:_applyWindAngle(angle, true)
		self._windTargetAngle = nil
	end
	return true
end

function OceanRenderer:_updateLiveWind(dt)
	local target = self._windTargetAngle
	if target == nil then
		return
	end
	local delta = wrapAngleDelta(target - (self.WindAngleRad or 0))
	local step = math.clamp(finiteNumber(dt, 0), 0, 0.25)
	if math.abs(delta) < 0.001 then
		self:_applyWindAngle(target, true)
		self._windTargetAngle = nil
		return
	end
	-- ~2.5 rad/s exponential ease toward the new replicated wind heading.
	local nextAngle = (self.WindAngleRad or 0) + delta * (1 - math.exp(-step * 2.5))
	self.WindAngleRad = nextAngle
	self.WindX, self.WindZ = cos(nextAngle), sin(nextAngle)
	self.ChopX2, self.ChopZ2 = cos(nextAngle + 0.62), sin(nextAngle + 0.62)
	self.ChopX3, self.ChopZ3 = cos(nextAngle - 0.55), sin(nextAngle - 0.55)
	if abs(nextAngle - (self._windAppliedAngle or (nextAngle + 1))) >= 0.008 then
		self:_applyWindAngle(nextAngle, true)
	end
end

-- Reset renderer appearance scalars to the V6 config baseline, then apply
-- any look-profile overrides (specular, Fresnel, foam, UV).
function OceanRenderer:_applyLookScalars(profile)
	local cfg = self.Config
	self.SpecPower = cfg.SpecularPower or 64
	self.SpecStrength = cfg.SpecularStrength or 0.08
	self.SpecThreshold = cfg.SpecularThreshold or 0.58
	self.FresnelStrength = cfg.FresnelStrength or 0.16
	self.FoamRimThreshold = cfg.FoamRimThreshold or 0.68
	self.FoamRimWidth = cfg.FoamRimWidth or 0.40
	self.FoamNoiseAmount = cfg.FoamNoiseAmount or 0.36
	self.FoamDecay = cfg.FoamDecaySeconds or 5.0
	self.MaxFoamOpacity = self.PresetMaxFoam
	self.SpecCap = 0.18
	self.CausticCfg = table.clone(cfg.CausticOverlay or {})
	self.UVAngleOffsetDeg = 0
	self.FoamPatchOpacityMultiplier = 1.0
	self.FoamPatchSpawnRateMultiplier = 1.0
	if type(profile) ~= "table" then
		return
	end
	local v = lookNumber(profile, { "SpecularPower", "SpecPower" })
	if v ~= nil then self.SpecPower = math.clamp(v, 1, 512) end
	v = lookNumber(profile, { "SpecularStrength", "SpecStrength" })
	if v ~= nil then self.SpecStrength = math.clamp(v, 0, 1) end
	v = lookNumber(profile, { "SpecularThreshold", "SpecThreshold" })
	if v ~= nil then self.SpecThreshold = math.clamp(v, 0.01, 0.99) end
	v = lookNumber(profile, { "FresnelStrength" })
	if v ~= nil then self.FresnelStrength = math.clamp(v, 0, 1) end
	v = lookNumber(profile, { "FoamRimThreshold" })
	if v ~= nil then self.FoamRimThreshold = math.clamp(v, 0, 1) end
	v = lookNumber(profile, { "FoamRimWidth" })
	if v ~= nil then self.FoamRimWidth = math.max(v, 0.01) end
	v = lookNumber(profile, { "FoamNoiseAmount" })
	if v ~= nil then self.FoamNoiseAmount = math.clamp(v, 0, 2) end
	v = lookNumber(profile, { "FoamDecaySeconds", "FoamDecay" })
	if v ~= nil then self.FoamDecay = math.max(v, 0.1) end
	v = lookNumber(profile, { "MaxFoamOpacity", "FoamMaxOpacity" })
	if v ~= nil then self.MaxFoamOpacity = math.clamp(v, 0, 1) end
	v = lookNumber(profile, { "SpecularCap", "SpecCap" })
	if v ~= nil then self.SpecCap = math.clamp(v, 0, 0.18) end
	local scrollMult = lookNumber(profile, { "ScrollMultiplier", "ScrollFactor", "UVScrollMultiplier" })
	if scrollMult ~= nil then
		local base = cfg.CausticOverlay or {}
		self.CausticCfg.ScrollU = (base.ScrollU or -0.01663) * scrollMult
		self.CausticCfg.ScrollV = (base.ScrollV or 0.00417) * scrollMult
	end
	v = lookNumber(profile, { "TilePeriod", "UvTilePeriod", "UVTilePeriod" })
	if v ~= nil and v > 0 then self.CausticCfg.TilePeriod = v end
	v = lookNumber(profile, { "ScrollU", "UvScrollU", "UVScrollU" })
	if v ~= nil then self.CausticCfg.ScrollU = v end
	v = lookNumber(profile, { "ScrollV", "UvScrollV", "UVScrollV" })
	if v ~= nil then self.CausticCfg.ScrollV = v end
	v = lookNumber(profile, { "UVAngleOffsetDeg", "UvAngleOffsetDeg", "AngleOffsetDeg", "UVAngleOffset", "UvAngleOffset" })
	if v ~= nil then self.UVAngleOffsetDeg = v end
	-- Preserve pooled-patch multipliers for client VFX readers / diagnostics.
	v = lookNumber(profile, { "FoamPatchOpacityMultiplier" })
	self.FoamPatchOpacityMultiplier = if v ~= nil then v else 1.0
	v = lookNumber(profile, { "FoamPatchSpawnRateMultiplier" })
	self.FoamPatchSpawnRateMultiplier = if v ~= nil then v else 1.0
end

local snapshotAppearanceMaps

function OceanRenderer:_publishVisualState()
	if Workspace == nil then
		return
	end
	local stage = self.ActiveStageProfile or DEFAULT_STAGE
	local look = self.ActiveLookId or DEFAULT_LOOK_ID
	local blendAlpha = if self._lookBlend ~= nil then (self._lookBlend.Alpha or 0) else 1
	local targets = { Workspace, self.Folder }
	local ok, poolDebug = pcall(function()
		return Workspace:FindFirstChild("PoolDebug")
	end)
	if ok and poolDebug ~= nil then
		targets[#targets + 1] = poolDebug
	end
	local maps = snapshotAppearanceMaps(self._lookTemplateInstance)
	local appliedProfile = nil
	if self.LookProfiles ~= nil and type(self._lookTemplateApplied) == "string" then
		local okP, resolved = pcall(resolveLookProfile, self.LookProfiles, self._lookTemplateApplied)
		if okP and type(resolved) == "table" then
			appliedProfile = resolved
		end
	end
	local material = if type(appliedProfile) == "table" then appliedProfile.Material else nil
	if maps == nil or (maps.Color == nil or maps.Color == "") then
		maps = self._lookTemplateMaps or maps
	end
	if type(material) == "table" and (maps == nil or maps.Color == nil or maps.Color == "") then
		maps = {
			Color = tostring(material.ColorMapAsset or ""),
			Normal = tostring(material.NormalMapAsset or ""),
			Roughness = tostring(material.RoughnessMapAsset or ""),
			Metalness = tostring(material.MetalnessMapAsset or ""),
		}
	end
	self._lookTemplateMaps = maps or { Color = "", Normal = "", Roughness = "", Metalness = "" }
	for i = 1, #targets do
		local inst = targets[i]
		if inst ~= nil then
			pcall(function()
				inst:SetAttribute("ActiveStageProfile", stage)
				inst:SetAttribute("OceanLookActive", look)
				inst:SetAttribute("OceanLookTemplateRequested", self._lookTemplateRequested)
				inst:SetAttribute("OceanLookTemplateApplied", self._lookTemplateApplied)
				inst:SetAttribute("OceanLookTemplateMissing", self._lookTemplateMissing == true)
				inst:SetAttribute("OceanLookTemplateFallback", self._lookTemplateFallback == true)
				inst:SetAttribute("OceanLookTemplateColor", maps.Color or "")
				inst:SetAttribute("OceanLookTemplateNormal", maps.Normal or "")
				inst:SetAttribute("OceanLookTemplateRoughness", maps.Roughness or "")
				inst:SetAttribute("OceanLookTemplateMetalness", maps.Metalness or "")
				inst:SetAttribute("OceanLookTransitioning", self._lookBlend ~= nil)
				inst:SetAttribute("OceanLookTransitionAlpha", blendAlpha)
			end)
		end
	end
end

snapshotAppearanceMaps = function(template)
	local out = { Color = "", Normal = "", Roughness = "", Metalness = "" }
	if template == nil then
		return out
	end
	local function text(value: any): string
		if value == nil then
			return ""
		end
		local ok, str = pcall(tostring, value)
		if not ok or type(str) ~= "string" or str == "nil" then
			return ""
		end
		return str
	end
	pcall(function()
		local c = template.ColorMap
		if c ~= nil then out.Color = text(c) end
	end)
	pcall(function()
		local n = template.NormalMap
		if n ~= nil then out.Normal = text(n) end
	end)
	pcall(function()
		local r = template.RoughnessMap
		if r ~= nil then out.Roughness = text(r) end
	end)
	pcall(function()
		local m = template.MetalnessMap
		if m ~= nil then out.Metalness = text(m) end
	end)
	return out
end

-- Resolve the pre-authored SurfaceAppearance template for a look. Unknown or
-- missing look templates fall back to NorthAtlanticV6 (and then the legacy
-- StormWaterAppearance template). Diagnostics report the exact outcome; a
-- protected call that does not throw is never treated as proof of a map swap.
function OceanRenderer:_resolveLookTemplate(lookId)
	local requested = if type(lookId) == "string" and lookId ~= "" then lookId else (self.ActiveLookId or DEFAULT_LOOK_ID)
	local templates = self.LookTemplates
	local template = nil
	if type(templates) == "table" then
		template = templates[requested]
	end
	local applied = requested
	local missing = template == nil
	local fallback = false
	if template == nil then
		if type(templates) == "table" then
			template = templates[DEFAULT_LOOK_ID]
			if template ~= nil then
				applied = DEFAULT_LOOK_ID
			end
		end
		if template == nil then
			template = self.OverlayTemplate
			if template ~= nil then
				applied = DEFAULT_LOOK_ID
			end
		end
		fallback = template ~= nil and requested ~= DEFAULT_LOOK_ID
	end
	if template == nil then
		applied = nil
	end
	self._lookTemplateRequested = requested
	self._lookTemplateApplied = applied
	self._lookTemplateMissing = template == nil
	self._lookTemplateFallback = fallback
	self._lookTemplateInstance = template
	self._lookTemplateMaps = snapshotAppearanceMaps(template)
	return template
end

function OceanRenderer:_applyLookTemplateToLOD(lod, template)
	if lod == nil or lod.meshPart == nil then
		return
	end
	if lod.overlay ~= nil then
		pcall(function()
			lod.overlay:Destroy()
		end)
		lod.overlay = nil
	end
	for _, child in ipairs(lod.meshPart:GetChildren()) do
		if child:IsA("SurfaceAppearance") then
			pcall(function()
				child:Destroy()
			end)
		end
	end
	if template == nil then
		return
	end
	local ok, appearance = pcall(function()
		return template:Clone()
	end)
	if not ok or appearance == nil then
		self._lookTemplateMissing = true
		return
	end
	appearance.Name = "OceanLookSurfaceAppearance"
	appearance.Parent = lod.meshPart
	lod.overlay = appearance
end

function OceanRenderer:_refreshLookTemplateOnLODs()
	for i = 1, #self.LODs do
		self:_applyLookTemplateToLOD(self.LODs[i], self._lookTemplateInstance)
	end
end

function OceanRenderer:_pollWeatherStage()
	local ok, raw = pcall(function()
		return Workspace:GetAttribute("StormWeatherStage")
	end)
	local resolved = self:_resolveStageName(if ok then raw else nil)
	if resolved ~= self.StageTargetName then
		if self:_setStage(resolved, false) then
			self:_publishVisualState()
		end
	end
end

function OceanRenderer:_forceShadeRefresh()
	if not self.Running then
		return
	end
	local cam = Workspace.CurrentCamera
	if cam == nil then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local camPos = cam.CFrame.Position
	for i = 1, #self.LODs do
		local lod = self.LODs[i]
		if #lod.shadeSlices > 0 then
			self:_updateShadingAll(lod, now, camPos)
		end
	end
end

local function captureLookScalars(renderer)
	local caustic = renderer.CausticCfg or {}
	return {
		SpecPower = renderer.SpecPower,
		SpecStrength = renderer.SpecStrength,
		SpecThreshold = renderer.SpecThreshold,
		FresnelStrength = renderer.FresnelStrength,
		SpecCap = renderer.SpecCap,
		FoamRimThreshold = renderer.FoamRimThreshold,
		FoamRimWidth = renderer.FoamRimWidth,
		FoamNoiseAmount = renderer.FoamNoiseAmount,
		FoamDecay = renderer.FoamDecay,
		MaxFoamOpacity = renderer.MaxFoamOpacity,
		UVAngleOffsetDeg = renderer.UVAngleOffsetDeg,
		FoamPatchOpacityMultiplier = renderer.FoamPatchOpacityMultiplier,
		FoamPatchSpawnRateMultiplier = renderer.FoamPatchSpawnRateMultiplier,
		TilePeriod = caustic.TilePeriod or 70,
		ScrollU = caustic.ScrollU or -0.01663,
		ScrollV = caustic.ScrollV or 0.00417,
	}
end

local function lerpNum(a, b, t, fallback)
	local fa = finiteNumber(a, fallback)
	local fb = finiteNumber(b, fa)
	return fa + (fb - fa) * t
end

local function applyLookScalarsMix(renderer, from, to, t)
	if type(from) ~= "table" or type(to) ~= "table" then
		return
	end
	local a = clamp01(t)
	renderer.SpecPower = lerpNum(from.SpecPower, to.SpecPower, a, 64)
	renderer.SpecStrength = lerpNum(from.SpecStrength, to.SpecStrength, a, 0.08)
	renderer.SpecThreshold = lerpNum(from.SpecThreshold, to.SpecThreshold, a, 0.58)
	renderer.FresnelStrength = lerpNum(from.FresnelStrength, to.FresnelStrength, a, 0.16)
	renderer.SpecCap = math.clamp(lerpNum(from.SpecCap, to.SpecCap, a, 0.18), 0, 0.18)
	renderer.FoamRimThreshold = lerpNum(from.FoamRimThreshold, to.FoamRimThreshold, a, 0.70)
	renderer.FoamRimWidth = math.max(0.01, lerpNum(from.FoamRimWidth, to.FoamRimWidth, a, 0.40))
	renderer.FoamNoiseAmount = lerpNum(from.FoamNoiseAmount, to.FoamNoiseAmount, a, 0.36)
	renderer.FoamDecay = math.max(0.1, lerpNum(from.FoamDecay, to.FoamDecay, a, 5.0))
	renderer.MaxFoamOpacity = lerpNum(from.MaxFoamOpacity, to.MaxFoamOpacity, a, 0.80)
	renderer.UVAngleOffsetDeg = lerpNum(from.UVAngleOffsetDeg, to.UVAngleOffsetDeg, a, 0)
	renderer.FoamPatchOpacityMultiplier = lerpNum(from.FoamPatchOpacityMultiplier, to.FoamPatchOpacityMultiplier, a, 1)
	renderer.FoamPatchSpawnRateMultiplier = lerpNum(from.FoamPatchSpawnRateMultiplier, to.FoamPatchSpawnRateMultiplier, a, 1)
	renderer.CausticCfg = renderer.CausticCfg or {}
	renderer.CausticCfg.TilePeriod = lerpNum(from.TilePeriod, to.TilePeriod, a, 70)
	renderer.CausticCfg.ScrollU = lerpNum(from.ScrollU, to.ScrollU, a, -0.01663)
	renderer.CausticCfg.ScrollV = lerpNum(from.ScrollV, to.ScrollV, a, 0.00417)
	renderer:_refreshUVBasis()
end

function OceanRenderer:_updateLookBlend(dt)
	local blend = self._lookBlend
	if blend == nil then
		return
	end
	blend.Alpha = math.min(1, (blend.Alpha or 0) + math.clamp(finiteNumber(dt, 0), 0, 0.25) / LOOK_BLEND_SECONDS)
	applyLookScalarsMix(self, blend.FromScalars, blend.ToScalars, smooth01(blend.Alpha))
	self._paletteDirty = true
	self:_refreshPaletteLUTs()
	if blend.Alpha >= 1 then
		self._lookBlend = nil
		self:_publishVisualState()
	end
end

-- Apply a validated look profile (V6 / AbyssalGlass / WindCombedSteel or any
-- future profile exposed by StormOceanLookProfiles). Visual response only:
-- never rebuilds the mesh, never touches wave physics or base config tables.
function OceanRenderer:setLook(lookId)
	if type(lookId) ~= "string" or lookId == "" then
		return false, "invalid look id"
	end
	local lookModule = self.LookProfiles
	if lookModule == nil then
		lookModule = resolveLookProfilesModule(nil)
		self.LookProfiles = lookModule
		self._lookProfilesMissing = lookModule == nil
	end
	if lookModule == nil then
		return false, "look profiles unavailable"
	end
	local profile = resolveLookProfile(lookModule, lookId)
	if profile == nil then
		return false, "unknown look id: " .. lookId
	end
	local canonicalId = lookId
	if type(profile.Id) == "string" and profile.Id ~= "" then
		canonicalId = profile.Id
	elseif type(profile.Key) == "string" and profile.Key ~= "" then
		canonicalId = profile.Key
	elseif type(lookModule.resolveLook) == "function" then
		local ok, resolvedId = pcall(lookModule.resolveLook, lookId)
		if ok and type(resolvedId) == "string" and resolvedId ~= "" then
			canonicalId = resolvedId
		end
	end
	local prevProfile = self.LookProfile
	local prevId = self.ActiveLookId
	local prevScalars = captureLookScalars(self)
	local changing = self.Running and prevProfile ~= nil and prevId ~= canonicalId
	self.LookProfile = profile
	self.LookId = canonicalId
	self.ActiveLookId = canonicalId
	self._lookProfilesMissing = false
	self:_applyLookScalars(profile)
	local targetScalars = captureLookScalars(self)
	if changing then
		self._lookBlend = {
			FromProfile = prevProfile,
			ToProfile = profile,
			FromScalars = prevScalars,
			ToScalars = targetScalars,
			Alpha = 0,
		}
		applyLookScalarsMix(self, prevScalars, targetScalars, 0)
	else
		self._lookBlend = nil
	end
	self:_refreshUVBasis()
	self:_resolveLookTemplate(canonicalId)
	self:_applyCausticLook()
	if self._lookTemplateFallback then
		warn(string.format("[StormOceanRenderer] look template %s missing; keeping %s appearance fallback", tostring(canonicalId), tostring(self._lookTemplateApplied)))
	end
	if self.Running then
		self:_refreshLookTemplateOnLODs()
		for i = 1, #self.LODs do
			self:_refreshStatic(self.LODs[i])
		end
	end
	self._paletteDirty = true
	self:_refreshPaletteLUTs()
	self:_publishVisualState()
	self:_forceShadeRefresh()
	return true
end

function OceanRenderer:_waveCreateOpts()
	local identity = self.WaveIdentity or {}
	return {
		seed = identity.Seed or self.Config.Seed or 74021,
		referenceTime = identity.Epoch or 0,
		presetRevision = identity.PresetRevision or 0,
		configVersion = identity.ConfigVersion or 1,
	}
end

function OceanRenderer:getWaveIdentity()
	local identity = self.WaveIdentity or OceanRenderer.normalizeWaveIdentity(nil, {
		Seed = self.Config.Seed or 74021,
		Epoch = 0,
		Preset = self.PresetName,
	})
	return {
		Seed = identity.Seed,
		Epoch = identity.Epoch,
		Preset = identity.Preset or self.PresetName,
		PresetRevision = identity.PresetRevision,
		ConfigVersion = identity.ConfigVersion,
		IdentityHash = identity.IdentityHash,
	}
end

function OceanRenderer:_publishWaveIdentity()
	if self.WaveIdentity == nil then
		return
	end
	local identity = self.WaveIdentity
	local ws = if self.LODs[1] ~= nil then self.LODs[1].waves else nil
	local bankHash = if ws ~= nil and type(ws.debugHashString) == "string" then ws.debugHashString else ""
	local values = {
		OceanWaveSeed = identity.Seed,
		OceanWaveEpoch = identity.Epoch,
		OceanWavePreset = identity.Preset,
		OceanWavePresetRevision = identity.PresetRevision,
		OceanWaveConfigVersion = identity.ConfigVersion,
		OceanWaveIdentityHash = identity.IdentityHash,
		OceanWaveDebugHash = bankHash,
	}
	local targets = { self.Folder, Workspace:FindFirstChild("PoolDebug") }
	for i = 1, #targets do
		local inst = targets[i]
		if inst ~= nil then
			for key, value in pairs(values) do
				pcall(function()
					inst:SetAttribute(key, value)
				end)
			end
		end
	end
end

function OceanRenderer:_filterConfigForSpec(spec, spacing)
	local ring = nil
	local ringPlan = self.VisualRingPlan or {}
	for i = 1, #ringPlan do
		if ringPlan[i].name == spec.name then
			ring = ringPlan[i]
			break
		end
	end
	local enabled = self.VisualRingsCfg == nil or self.VisualRingsCfg.Enabled ~= false
	local hard = if enabled and ring ~= nil and (ring.filterWavelength or 0) > 0
		then ring.filterWavelength
		else (spec.filterWavelength or self.Config.FilterWavelength or 0)
	if not enabled then
		hard = spec.filterWavelength or self.Config.FilterWavelength or 0
	end
	return {
		name = spec.name,
		ringName = spec.name,
		cells = spec.cells,
		size = spec.size,
		spacing = spacing,
		filterWavelength = hard,
		hardFilterWavelength = hard,
		minSamples = if ring ~= nil then ring.minSamples else (self.VisualRingsCfg.MinSamples or 4),
		fullSamples = if ring ~= nil then ring.fullSamples else (self.VisualRingsCfg.FullSamples or 6),
		useGeometryWeight = enabled,
	}
end

function OceanRenderer:_refreshRingDiagnostics(lod)
	local waves = if lod ~= nil then lod.waves else nil
	if waves == nil or type(waves._waves) ~= "table" then
		self.RingDiagnostics = {}
		return
	end
	local mobile = self.Mobile == true
	local plan = OceanRenderer.visualRingSpecs(self.Config, mobile)
	local nearLod = lod or self.LODs[1]
	for i = 1, #plan do
		local ring = plan[i]
		if nearLod ~= nil and ring.name == nearLod.spec.name then
			local fc = nearLod.visualFilterCfg
			ring.cells = nearLod.cells
			ring.size = nearLod.spec.size
			ring.spacing = if fc ~= nil then fc.spacing else (nearLod.gridCenterSpacing or 0)
			ring.filterWavelength = if fc ~= nil then fc.filterWavelength else (nearLod.filterWavelength or 0)
			ring.visible = true
			ring.cadenceHz = if nearLod.snapshotHz and nearLod.snapshotHz > 0 then nearLod.snapshotHz else ring.cadenceHz
		end
		plan[i] = OceanRenderer.evaluateVisualRing(waves._waves, ring)
		plan[i].cadenceHz = ring.cadenceHz
		plan[i].diagnosticCadenceHz = ring.cadenceHz
		plan[i].visible = ring.visible
	end
	self.RingDiagnostics = plan
end

function OceanRenderer:_pollOceanIdentity(dt)
	if self._applyingIdentity then
		return false
	end
	self._identityAccum = (self._identityAccum or 0) + (dt or 0)
	if self._identityAccum < 0.5 then
		return false
	end
	self._identityAccum = 0
	if Workspace == nil or type(Workspace.GetAttribute) ~= "function" then
		return false
	end
	local ok, attrs = pcall(function()
		return {
			Seed = Workspace:GetAttribute("OceanWaveSeed"),
			Epoch = Workspace:GetAttribute("OceanWaveEpoch"),
			Preset = Workspace:GetAttribute("StormOceanPresetName"),
			PresetRevision = Workspace:GetAttribute("OceanPresetRevision"),
			ConfigVersion = Workspace:GetAttribute("OceanConfigVersion"),
		}
	end)
	if not ok or type(attrs) ~= "table" then
		return false
	end
	if attrs.Seed == nil and attrs.Epoch == nil and attrs.Preset == nil
		and attrs.PresetRevision == nil and attrs.ConfigVersion == nil then
		return false
	end
	local nextIdentity = OceanRenderer.normalizeWaveIdentity(attrs, self.WaveIdentity)
	if nextIdentity.IdentityHash == (self.WaveIdentity and self.WaveIdentity.IdentityHash) then
		return false
	end
	return self:applyOceanIdentity(nextIdentity)
end

--- Rebuild local wave sets from canonical identity inputs (never a client
-- authority: only reconstructs deterministically from the replicated snapshot).
function OceanRenderer:applyOceanIdentity(ocean)
	if type(ocean) ~= "table" then
		return false
	end
	if self._applyingIdentity then
		return false
	end
	local defaults = self.WaveIdentity or {
		Seed = self.Config.Seed or 74021,
		Epoch = 0,
		Preset = self.PresetName,
		PresetRevision = 0,
		ConfigVersion = 1,
	}
	local nextIdentity = OceanRenderer.normalizeWaveIdentity(ocean, defaults)
	-- Keep the current preset when the snapshot omits/uses an unknown preset.
	if type(ocean.Preset or ocean.preset or ocean.PresetName or ocean.presetName) ~= "string" then
		nextIdentity.Preset = self.PresetName
	elseif type(self.Config.PresetOverrides) == "table" and self.Config.PresetOverrides[nextIdentity.Preset] == nil then
		nextIdentity.Preset = self.PresetName
	end
	if self.WaveIdentity ~= nil
		and nextIdentity.Seed == self.WaveIdentity.Seed
		and nextIdentity.Epoch == self.WaveIdentity.Epoch
		and nextIdentity.Preset == self.WaveIdentity.Preset
		and nextIdentity.PresetRevision == self.WaveIdentity.PresetRevision
		and nextIdentity.ConfigVersion == self.WaveIdentity.ConfigVersion then
		return false
	end
	self._applyingIdentity = true
	local ok, err = pcall(function()
		self.WaveIdentity = nextIdentity
		self.PresetName = nextIdentity.Preset
		local presetCfg = self.Config.PresetOverrides and self.Config.PresetOverrides[self.PresetName]
		self.PresetMaxFoam = (presetCfg and presetCfg.maxFoamOpacity) or self.Config.MaxFoamOpacity
		self.MaxFoamOpacity = self.PresetMaxFoam
		if self.LookProfile ~= nil then
			self:_applyLookScalars(self.LookProfile)
		end
		if self.Running then
			local OceanWaves = self.OceanWaves
			local now = Workspace:GetServerTimeNow()
			local cam = Workspace.CurrentCamera
			local camPos = if cam ~= nil then cam.CFrame.Position else Vector3.zero
			for i = 1, #self.LODs do
				local lod = self.LODs[i]
				local waves = self.StormWaveSet.create(OceanWaves, self.Config, self.PresetName, self:_waveCreateOpts())
				if waves ~= nil then
					waves._stateSyncLocked = true
				end
				local fc = lod.visualFilterCfg or self:_filterConfigForSpec(lod.spec, lod.gridCenterSpacing or lod.cellSize)
				prepareWaveArrays(OceanWaves, lod, waves, fc.filterWavelength, fc)
				lod.stateVersion = -1
				lod.visualFilterCfg = fc
				lod.filterWavelength = fc.filterWavelength
				self:_syncSeaState(lod, now, true)
				local foam = lod.foam
				for j = 1, lod.vertCount do
					foam[j] = 0
				end
				self:_refreshStatic(lod)
				self:_fullSnapshot(lod, now)
				for si = 1, #lod.shadeSlices do
					self:_updateShadingSlice(lod, lod.shadeSlices[si], now, camPos)
				end
				self:_updateUVAll(lod, now - self.DisplayEpoch)
				lod.geoFullMs = 0
				lod.snapshotChunksPerFrame = nil
				lod.shadeSliceMs = 0
			end
			self:_refreshRingDiagnostics(self.LODs[1])
			self:_publishWaveStats()
			self:_publishDiagnostics()
		end
		self:_publishWaveIdentity()
	end)
	self._applyingIdentity = false
	if not ok then
		warn(string.format("[StormOceanRenderer] applyOceanIdentity failed: %s", tostring(err)))
		return false
	end
	return true
end

function OceanRenderer:getWaveSet()
	if self.LODs[1] ~= nil then
		return self.LODs[1].waves
	end
	return nil
end

-- Folder under Workspace.WorldRevealVisuals.ExteriorOceanVisual so
-- WorldRevealClient can hide the ocean via LocalTransparencyModifier.
function OceanRenderer:getVisualFolder()
	return self.VisualFolder or self.Folder
end

-- Re-read the waterfall gate plane when present; fall back to contract
-- constants.  Returns true when the gate position/direction changed.
function OceanRenderer:_refreshRegionGate()
	local regionCfg = self.Config.OceanRegion
	local pos = if regionCfg ~= nil and regionCfg.GatePosition ~= nil then regionCfg.GatePosition else REGION_FALLBACK_POSITION
	local look = if regionCfg ~= nil and regionCfg.GateLook ~= nil then regionCfg.GateLook else REGION_FALLBACK_LOOK
	local fromPart = false
	if Workspace ~= nil then
		local ok, part = pcall(function()
			local intro = Workspace:FindFirstChild("IntroSequence")
			if intro == nil then
				return nil
			end
			local wf = intro:FindFirstChild("WaterfallSystem")
			if wf == nil then
				return nil
			end
			return wf:FindFirstChild("WaterfallGatePlane")
		end)
		if ok and part ~= nil and type(part.IsA) == "function" and part:IsA("BasePart") then
			pos = part.Position
			local lv = part.CFrame.LookVector
			if lv.Magnitude > 1.0e-6 then
				look = lv.Unit
			end
			fromPart = true
		end
	end
	local transition = tonumber(self.Config.RegionTransitionLength)
		or (if regionCfg ~= nil then tonumber(regionCfg.TransitionLength) else nil)
		or REGION_TRANSITION_LENGTH
	local caveY = tonumber(self.Config.RegionCaveWaterY)
		or (if regionCfg ~= nil then tonumber(regionCfg.CaveWaterY) else nil)
		or REGION_CAVE_WATER_Y
	local corridorHalf = if regionCfg ~= nil then tonumber(regionCfg.CaveCorridorHalfWidth) else nil
	local corridorOuter = if regionCfg ~= nil then tonumber(regionCfg.CaveCorridorOuterHalfWidth) else nil
	local corridorLength = if regionCfg ~= nil then tonumber(regionCfg.CaveCorridorLength) else nil
	local old = self.Region
	local changed = old == nil
		or old.FromPart ~= fromPart
		or old.Transition ~= transition
		or old.CaveWaterY ~= caveY
		or old.CorridorHalfWidth ~= corridorHalf
		or old.CorridorOuterHalfWidth ~= corridorOuter
		or old.CorridorLength ~= corridorLength
		or (old.Position - pos).Magnitude > 1.0e-4
		or (old.Look - look).Magnitude > 1.0e-5
	if changed then
		self.Region = {
			Position = pos,
			Look = look,
			Transition = transition,
			CaveWaterY = caveY,
			FromPart = fromPart,
			CorridorHalfWidth = corridorHalf,
			CorridorOuterHalfWidth = corridorOuter,
			CorridorLength = corridorLength,
		}
	end
	return changed
end

-- Pure region alpha at world XZ; uses the shared WaterSurfaceSampler formula.
function OceanRenderer:_regionBlendAt(wx, wz)
	local r = self.Region
	local sampler = self.WaterSurfaceSampler
	if sampler ~= nil and type(sampler.computeRegionBlend) == "function" then
		return sampler.computeRegionBlend(
			Vector3.new(wx, 0, wz),
			r.Position,
			r.Look,
			r.Transition,
			r.CorridorHalfWidth,
			r.CorridorOuterHalfWidth,
			r.CorridorLength
		)
	end
	local dx = wx - r.Position.X
	local dy = 0 - r.Position.Y
	local dz = wz - r.Position.Z
	local along = dx * r.Look.X + dy * r.Look.Y + dz * r.Look.Z
	local oceanAlong = smooth01(along / math.max(r.Transition, 1.0e-4))
	if r.CorridorHalfWidth == nil then
		return oceanAlong
	end
	local inner = math.max(r.CorridorHalfWidth, 0)
	local outer = math.max(r.CorridorOuterHalfWidth or (inner + 18), inner + 1e-3)
	local depth = math.max(r.CorridorLength or 220, 1)
	local rx, rz = -r.Look.Z, r.Look.X
	local rmag = math.sqrt(rx * rx + rz * rz)
	if rmag > 1e-6 then
		rx /= rmag
		rz /= rmag
	else
		rx, rz = 1, 0
	end
	local lateral = math.abs(dx * rx + dz * rz)
	local outsideLateral = smooth01((lateral - inner) / (outer - inner))
	local caveLong = if along <= 0
		then (if along >= -depth then 1 else 0)
		else (1 - oceanAlong)
	return 1 - (1 - outsideLateral) * caveLong
end

-- Precompute per-vertex region alpha for a LOD.  Called on build, recenter
-- and preset changes, never per frame; the geometry loop only multiplies by
-- the cached array (0/1 fast paths skip the multiply).
function OceanRenderer:_refreshRegionBlend(lod)
	local n = lod.vertCount
	local blend = lod.regionBlend
	if blend == nil then
		blend = table.create(n, 1)
		lod.regionBlend = blend
	end
	local ox, oz = lod.originX, lod.originZ
	local baseX, baseZ = lod.baseX, lod.baseZ
	local r = self.Region
	local half = lod.half or 0
	local transition = math.max(r.Transition, 1.0e-4)

	-- Bounding-box early-out: if the whole grid lies beyond the transition
	-- band (or entirely inside the cave) skip the per-vertex blend loop.
	local minProj, maxProj = math.huge, -math.huge
	for ci = 1, 4 do
		local wx = ox + (if ci == 1 or ci == 3 then -half else half)
		local wz = oz + (if ci <= 2 then -half else half)
		local proj = (wx - r.Position.X) * r.Look.X
			+ (0 - r.Position.Y) * r.Look.Y
			+ (wz - r.Position.Z) * r.Look.Z
		if proj < minProj then minProj = proj end
		if proj > maxProj then maxProj = proj end
	end
	if minProj >= transition then
		for j = 1, n do
			blend[j] = 1.0
		end
		lod.regionAffected = false
		if lod.geoChunks ~= nil then
			for ci = 1, #lod.geoChunks do
				lod.geoChunks[ci].regionAffected = false
			end
		end
		return
	end
	if maxProj <= 0.0 then
		local caveWholeGrid = r.CorridorHalfWidth == nil
		if not caveWholeGrid then
			-- Finite tunnel corridor: only an all-cave grid if its entire box is
			-- inside the lateral corridor and within the tunnel length.
			local rx, rz = -r.Look.Z, r.Look.X
			local rmag = math.sqrt(rx * rx + rz * rz)
			if rmag > 1e-6 then
				rx /= rmag
				rz /= rmag
			else
				rx, rz = 1, 0
			end
			local maxLateral = 0
			local minAlong = math.huge
			for ci = 1, 4 do
				local wx = ox + (if ci == 1 or ci == 3 then -half else half)
				local wz = oz + (if ci <= 2 then -half else half)
				local dx = wx - r.Position.X
				local dz = wz - r.Position.Z
				local lateral = math.abs(dx * rx + dz * rz)
				local along = dx * r.Look.X + (0 - r.Position.Y) * r.Look.Y + dz * r.Look.Z
				if lateral > maxLateral then maxLateral = lateral end
				if along < minAlong then minAlong = along end
			end
			caveWholeGrid = maxLateral <= r.CorridorHalfWidth and minAlong >= -(r.CorridorLength or 220)
		end
		if caveWholeGrid then
			for j = 1, n do
				blend[j] = 0.0
			end
			lod.regionAffected = true
			if lod.geoChunks ~= nil then
				for ci = 1, #lod.geoChunks do
					lod.geoChunks[ci].regionAffected = true
				end
			end
			return
		end
	end

	local affected = false
	for j = 1, n do
		local a = self:_regionBlendAt(ox + baseX[j], oz + baseZ[j])
		blend[j] = a
		if a < 1.0 then
			affected = true
		end
	end
	lod.regionAffected = affected

	-- Per-chunk early-out for the geometry inner loop (chunks are contiguous
	-- vertex ranges; chunks fully outside the transition band skip the blend).
	if lod.geoChunks ~= nil then
		for ci = 1, #lod.geoChunks do
			local chunk = lod.geoChunks[ci]
			local any = false
			for j = chunk.start, chunk.stop do
				if blend[j] < 1.0 then
					any = true
					break
				end
			end
			chunk.regionAffected = any
		end
	end
end

-- Publish multi-scale spectrum metadata for Studio QA (own folder + PoolDebug).
function OceanRenderer:_publishWaveStats()
	local near = self.LODs[1]
	local ws = if near ~= nil then near.waves else nil
	if ws == nil then
		return
	end
	local cc = ws.classCounts or {}
	local ca = ws.classAmplitudes or {}
	local small = cc.small or 0
	local medium = cc.medium or 0
	local big = cc.big or 0
	local huge = cc.huge or 0
	local classText = string.format("small=%d,medium=%d,big=%d,huge=%d", small, medium, big, huge)
	local stateName = ws.seaStateName or "VeryRough"
	local stateTarget = ws.seaStateTarget or stateName
	local rareStrength = ws.rareStrength or 0
	local rareActive = ws.rareActive == true
	local rareNext = nil
	if self.SeaStateController ~= nil and type(self.SeaStateController.getNextEscalation) == "function" then
		local ok, value = pcall(self.SeaStateController.getNextEscalation)
		if ok and type(value) == "number" then
			rareNext = value
		end
	end
	local waveTimeScale = if ws.config ~= nil then (ws.config.timeScale or 1) else 1
	local waveComponentCount = if ws.waveCount ~= nil then ws.waveCount else #(ws._waves or {})
	local dominantOmega = 0
	local dominantAmp = -1
	local wavesList = ws._waves or {}
	for i = 1, #wavesList do
		local w = wavesList[i]
		local amp = w.amplitude or 0
		if amp > dominantAmp then
			dominantAmp = amp
			dominantOmega = w.angularFrequency or 0
		end
	end
	local wavePeriodDominant = if dominantOmega > 1.0e-6 then (2.0 * math.pi / dominantOmega) else 0
	local targets = { self.Folder, Workspace:FindFirstChild("PoolDebug") }
	for i = 1, #targets do
		local inst = targets[i]
		if inst ~= nil then
			inst:SetAttribute("WaveTimeScale", waveTimeScale)
			inst:SetAttribute("WavePeriodDominant", wavePeriodDominant)
			inst:SetAttribute("WaveComponentCount", waveComponentCount)
			inst:SetAttribute("WaveClasses", classText)
			inst:SetAttribute("WaveSmall", small)
			inst:SetAttribute("WaveMedium", medium)
			inst:SetAttribute("WaveBig", big)
			inst:SetAttribute("WaveHuge", huge)
			inst:SetAttribute("WaveMaxAmplitude", ws.maxAmplitude or 0)
			inst:SetAttribute("WaveHugeAmplitude", ca.huge or 0)
			inst:SetAttribute("WaveSteepnessSum", ws.steepnessSum or 0)
			inst:SetAttribute("WaveHs", ws.spectrumHs or 0)
			inst:SetAttribute("WaveBaseHs", ws.baseHs or 0)
			inst:SetAttribute("SeaState", stateName)
			inst:SetAttribute("SeaStateTarget", stateTarget)
			inst:SetAttribute("SeaStateTransitioning", ws.seaStateTransitioning == true)
			inst:SetAttribute("SeaStateFoam", ws.foamMultiplier or 1)
			inst:SetAttribute("SeaStateBreakThreshold", ws.breakThreshold or 0.74)
			inst:SetAttribute("SeaStateSteepnessBudget", ws.stateSteepnessBudget or 0)
			inst:SetAttribute("SeaStateRareActive", rareActive)
			inst:SetAttribute("SeaStateRareStrength", rareStrength)
			inst:SetAttribute("SeaStateRareBoost", ws.rareBoost or 0)
			inst:SetAttribute("SeaStateRareNext", rareNext or 0)
			local identity = self.WaveIdentity or {}
			inst:SetAttribute("OceanWaveSeed", identity.Seed or 0)
			inst:SetAttribute("OceanWaveEpoch", identity.Epoch or 0)
			inst:SetAttribute("OceanWavePreset", identity.Preset or self.PresetName)
			inst:SetAttribute("OceanWavePresetRevision", identity.PresetRevision or 0)
			inst:SetAttribute("OceanWaveConfigVersion", identity.ConfigVersion or 1)
			inst:SetAttribute("OceanWaveIdentityHash", identity.IdentityHash or "")
			inst:SetAttribute("OceanWaveDebugHash", if ws.debugHashString ~= nil then ws.debugHashString else "")
			inst:SetAttribute("OceanRingPlanCount", #(self.RingDiagnostics or {}))
			inst:SetAttribute("OceanRingCount", #self.LODs)
			inst:SetAttribute("OceanEffectiveWaves", if near ~= nil then (near.waveCount + near.pk.count) else 0)
			inst:SetAttribute("OceanFilterMinWavelength", if near ~= nil and near.visualFilterCfg ~= nil then near.visualFilterCfg.filterWavelength or 0 else 0)
		end
	end
	-- Lightweight Workspace attributes for weather/audio hooks (optional).
	pcall(function()
		Workspace:SetAttribute("OceanSeaState", stateName)
		Workspace:SetAttribute("OceanSeaStateTarget", stateTarget)
		Workspace:SetAttribute("OceanRareWaveActive", rareActive)
		Workspace:SetAttribute("OceanRareWaveStrength", rareStrength)
	end)
end

function OceanRenderer:_applyAppearanceTextures(appearance)
	local cfg = self.CausticCfg
	if appearance == nil or cfg == nil then
		return
	end
	if type(cfg.ColorMapAsset) == "string" and cfg.ColorMapAsset ~= "" then
		pcall(function() appearance.ColorMap = cfg.ColorMapAsset end)
	end
	if type(cfg.NormalMapAsset) == "string" and cfg.NormalMapAsset ~= "" then
		pcall(function() appearance.NormalMap = cfg.NormalMapAsset end)
	end
	if type(cfg.RoughnessMapAsset) == "string" and cfg.RoughnessMapAsset ~= "" then
		pcall(function() appearance.RoughnessMap = cfg.RoughnessMapAsset end)
	end
	pcall(function() appearance.MetalnessMap = "" end)
	pcall(function() appearance.EmissiveMask = "" end)
end

-- Synchronise the shared sea state into a LOD's wave set + fast arrays.  The
-- wave set mutates amplitudes/steepness in place (phases untouched) and the
-- renderer refreshes its small wave arrays only when the state version moves.
function OceanRenderer:_syncSeaState(lod, time, force)
	local ws = if lod ~= nil then lod.waves else nil
	if ws == nil or ws.stateSync == nil then
		return false
	end
	if lod.snapshotActive and not force then
		return false
	end
	ws._stateSyncLocked = false
	local ok, ver = pcall(ws.stateSync, time, force == true)
	ws._stateSyncLocked = true
	if not ok or type(ver) ~= "number" then
		return false
	end
	if ver ~= lod.stateVersion then
		lod.stateVersion = ver
		local fc = lod.visualFilterCfg or self:_filterConfigForSpec(lod.spec, lod.gridCenterSpacing or lod.cellSize)
		lod.visualFilterCfg = fc
		lod.filterWavelength = fc.filterWavelength
		prepareWaveArrays(self.OceanWaves, lod, ws, fc.filterWavelength, fc)
		lod.sourceFoamThreshold = ws.config.foamThreshold or 0.64
		lod.sourceFoamFalloff = math.max(ws.config.foamFalloff or 0.28, 1.0e-4)
		lod.spectrumHs = ws.spectrumHs or 0
		self.StateFoam = ws.foamMultiplier or 1.0
		self.StateBreakThreshold = ws.breakThreshold or 0.74
		self.StateSteepness = ws.steepnessSum or 0
		self._stateDirty = true
		if lod == self.LODs[1] then
			self:_refreshRingDiagnostics(lod)
		end
		return true
	end
	return false
end

function OceanRenderer:_refreshStatic(lod)
	self:_refreshRegionBlend(lod)
	local n = lod.vertCount
	local ox, oz = lod.originX, lod.originZ
	local baseX, baseZ = lod.baseX, lod.baseZ
	local wobble, foamNoise = lod.wobble, lod.foamNoise
	local foamLace1, foamLace2 = lod.foamLace1, lod.foamLace2
	local detail = lod.detail or wobble
	local wxDir, wzDir = self.WindX, self.WindZ
	local cutoff = self.StormWaveSet.shoalCutoff(lod.waves)
	lod.shoreCutoff = cutoff
	local shoreDepth, shoreInfluence = lod.shoreDepth, lod.shoreInfluence

	for j = 1, n do
		local wx = ox + baseX[j]
		local wz = oz + baseZ[j]
		local depth = self.StormWaveSet.depthAt(self.Config, wx, wz)
		shoreDepth[j] = depth
		shoreInfluence[j] = cutoff > 0 and depth < cutoff

		wobble[j] = math.noise(wx * 0.028, wz * 0.028, 2.31) * 0.030
		local n1 = math.noise(wx * 0.060, wz * 0.060, 5.37)
		local n2 = math.noise(wx * 0.155, wz * 0.155, 9.13)
		local n3 = math.noise(wx * 0.340, wz * 0.340, 1.7)
		foamNoise[j] = (n1 * 0.56 + n2 * 0.34 + n3 * 0.10) * self.FoamNoiseAmount
		foamLace1[j] = math.noise(wx * 0.185, wz * 0.185, 13.1)
		foamLace2[j] = math.noise(wx * 0.440, wz * 0.440, 19.7)
		local along = wx * wxDir + wz * wzDir
		local cross = -wx * wzDir + wz * wxDir
		local s1 = math.noise(along * 0.032, cross * 0.100, 4.7)
		local s2 = math.noise(along * 0.080, cross * 0.220, 8.3)
		local fine = math.noise(wx * 0.15, wz * 0.15, 6.1)
		if detail ~= wobble then
			detail[j] = s1 * 0.022 + s2 * 0.014 + fine * 0.008
		end
		local jx = math.noise(wx * 0.013, wz * 0.013, 3.3) * 0.17
		local jz = math.noise(wx * 0.013, wz * 0.013, 7.7) * 0.17
		lod.uvJX[j], lod.uvJZ[j] = jx, jz
	end

	-- Precompute rotated base UVs (world-space, jittered) so the per-frame UV
	-- scroll pass only adds the scroll offset and never recomputes rotation.
	local baseU, baseV = lod.baseU, lod.baseV
	if baseU ~= nil and baseV ~= nil then
		local uvrc, uvrs = self.UVRC, self.UVRS
		local uvScale = 1 / (self.CausticCfg.TilePeriod or 70)
		local uvJX, uvJZ = lod.uvJX, lod.uvJZ
		for j = 1, n do
			local wx = ox + baseX[j]
			local wz = oz + baseZ[j]
			baseU[j] = (wx * uvrc - wz * uvrs) * uvScale + uvJX[j]
			baseV[j] = (wx * uvrs + wz * uvrc) * uvScale + uvJZ[j]
		end
	end
end

-- ---------------------------------------------------------------------------
-- Cave exclusion mask (live StillSurface pool, fallback PlungePool)
-- ---------------------------------------------------------------------------
function OceanRenderer:_findCavePoolPart()
	if Workspace == nil then
		return nil
	end
	local ok, part = pcall(function()
		local tunnel = Workspace:FindFirstChild("Tunnel")
		if tunnel ~= nil then
			local channel = tunnel:FindFirstChild("WaterChannel")
			if channel ~= nil then
				local still = channel:FindFirstChild("StillSurface")
				if still ~= nil then
					return still
				end
			end
			local still = tunnel:FindFirstChild("StillSurface", true)
			if still ~= nil then
				return still
			end
		end
		local plunge = Workspace:FindFirstChild("PlungePool")
		if plunge == nil then
			plunge = Workspace:FindFirstChild("PlungePool", true)
		end
		return plunge
	end)
	if ok and part ~= nil and type(part.IsA) == "function" and part:IsA("BasePart") then
		return part
	end
	return nil
end

-- Poll the live pool part.  Cheap: compares the cached part's CFrame/Size, and
-- only searches the hierarchy when no part is cached or after it is destroyed.
-- Returns true when the mask must be rebuilt (found/lost/CFrame/Size changed).
function OceanRenderer:_updateCavePool(dt)
	local changed = false
	local part = self.CavePoolPart
	if part ~= nil and part.Parent == nil then
		part = nil
		self.CavePoolPart = nil
		self.CavePoolFound = false
		self.CavePoolCFrame = nil
		self.CavePoolSize = nil
		changed = true
	end
	if part == nil then
		self._poolSearchAccum = (self._poolSearchAccum or 0) + math.max(finiteNumber(dt, 0), 0)
		if self._poolSearchAccum >= POOL_SEARCH_INTERVAL then
			self._poolSearchAccum = 0
			local found = self:_findCavePoolPart()
			if found ~= nil then
				self.CavePoolPart = found
				self.CavePoolFound = true
				self.CavePoolCFrame = found.CFrame
				self.CavePoolSize = found.Size
				changed = true
			end
		end
		return changed
	end
	local cframe = part.CFrame
	local size = part.Size
	local oldCFrame = self.CavePoolCFrame
	local oldSize = self.CavePoolSize
	if oldCFrame == nil or oldSize == nil or cframe ~= oldCFrame or size ~= oldSize then
		self.CavePoolCFrame = cframe
		self.CavePoolSize = size
		changed = true
	end
	return changed
end

-- Recompute per-triangle inclusion: exclude triangles intersecting the pool's
-- local XZ rectangle + margin (full triangle-vs-rect test, not centroid-only).
-- Base centre hole (spec.holeCells) is preserved.  Never called per frame;
-- callers rebuild only on recenter or pool CFrame/Size change.
function OceanRenderer:_computeCaveMask(lod)
	local total = lod.totalFaceCount or 0
	local included = table.create(total, true)
	local baseHole = lod.baseHole
	local hasPool = self.CavePoolFound and self.CavePoolCFrame ~= nil and self.CavePoolSize ~= nil
	if not hasPool or total == 0 then
		for t = 1, total do
			included[t] = not (baseHole ~= nil and baseHole[t] == true)
		end
		return included
	end
	local cframe = self.CavePoolCFrame
	local size = self.CavePoolSize
	local margin = self.CavePoolMargin or CAVE_POOL_MARGIN
	local hx, hz = size.X * 0.5 + margin, size.Z * 0.5 + margin
	local ox, oz = lod.originX, lod.originZ
	local baseX, baseZ = lod.baseX, lod.baseZ
	local vertCount = lod.vertCount
	local maskLX, maskLZ = lod.maskLX, lod.maskLZ
	if maskLX == nil or maskLZ == nil then
		maskLX = table.create(vertCount, 0)
		maskLZ = table.create(vertCount, 0)
		lod.maskLX, lod.maskLZ = maskLX, maskLZ
	end
	local poolY = cframe.Position.Y
	for j = 1, vertCount do
		local localPos = cframe:PointToObjectSpace(Vector3.new(ox + baseX[j], poolY, oz + baseZ[j]))
		maskLX[j] = localPos.X
		maskLZ[j] = localPos.Z
	end
	local corners = lod.triCorners
	for t = 1, total do
		if baseHole ~= nil and baseHole[t] then
			included[t] = false
		else
			local c = corners[t]
			included[t] = not OceanRenderer.triangleIntersectsRect(
				maskLX[c[1]], maskLZ[c[1]],
				maskLX[c[2]], maskLZ[c[2]],
				maskLX[c[3]], maskLZ[c[3]],
				hx, hz
			)
		end
	end
	return included
end

-- Rebuild mesh faces against the current cave mask, adding/removing only the
-- triangles that changed.  Existing vertex/normal/colour/UV IDs and per-corner
-- attributes are reused, so UVs/normals/colours survive recenter and pool
-- moves untouched.
function OceanRenderer:_refreshCaveMask(lod)
	if lod == nil or lod.mesh == nil or lod.triCorners == nil then
		return false
	end
	local included = self:_computeCaveMask(lod)
	local oldIncluded = lod.triIncluded
	local triFaceIds = lod.triFaceIds
	local mesh = lod.mesh
	local total = lod.totalFaceCount or 0
	local toRemove, toAdd = {}, {}
	for t = 1, total do
		local newIn = included[t] == true
		local oldIn = oldIncluded[t] == true
		if oldIn and not newIn then
			toRemove[#toRemove + 1] = t
		elseif newIn and not oldIn then
			toAdd[#toAdd + 1] = t
		end
	end
	local canRemove = type(mesh.RemoveFace) == "function"
	if #toRemove > 0 and canRemove then
		for i = 1, #toRemove do
			local t = toRemove[i]
			local faceId = triFaceIds[t]
			if faceId ~= nil and faceId ~= 0 then
				mesh:RemoveFace(faceId)
				triFaceIds[t] = 0
				oldIncluded[t] = false
			end
		end
	end
	if #toAdd > 0 then
		local vertexIds, normalIds, colorIds, uvIds = lod.vertexIds, lod.normalIds, lod.colorIds, lod.uvIds
		local triFaces = table.create(#toAdd)
		local attColors = table.create(#toAdd)
		local attNormals = table.create(#toAdd)
		local attUvs = if uvIds ~= nil then table.create(#toAdd) else nil
		local corners = lod.triCorners
		for k = 1, #toAdd do
			local c = corners[toAdd[k]]
			triFaces[k] = { vertexIds[c[1]], vertexIds[c[2]], vertexIds[c[3]] }
			attColors[k] = { colorIds[c[1]], colorIds[c[2]], colorIds[c[3]] }
			attNormals[k] = { normalIds[c[1]], normalIds[c[2]], normalIds[c[3]] }
			if attUvs ~= nil then
				attUvs[k] = { uvIds[c[1]], uvIds[c[2]], uvIds[c[3]] }
			end
		end
		local newFaceIds = mesh:BatchAdd(Enum.MeshAttribute.Face, triFaces)
		if newFaceIds ~= nil then
			mesh:BatchSetFaceAttributes(newFaceIds, attColors)
			mesh:BatchSetFaceAttributes(newFaceIds, attNormals)
			if attUvs ~= nil then
				mesh:BatchSetFaceAttributes(newFaceIds, attUvs)
			end
			for k = 1, #toAdd do
				local t = toAdd[k]
				triFaceIds[t] = newFaceIds[k]
				oldIncluded[t] = true
			end
		end
	end
	local faceCount = 0
	for t = 1, total do
		if oldIncluded[t] == true then
			faceCount += 1
		end
	end
	local oldTriCount = lod.triCount or 0
	lod.faceCount = faceCount
	lod.holeFaceCount = total - faceCount
	lod.triCount = faceCount
	self.TotalTriangles += faceCount - oldTriCount
	self.CaveMaskVersion += 1
	lod.caveMaskVersion = self.CaveMaskVersion
	return true
end

-- ---------------------------------------------------------------------------
-- Contract diagnostics (Workspace.PoolDebug + own folder)
-- ---------------------------------------------------------------------------
function OceanRenderer:_publishDiagnostics()
	if Workspace == nil then
		return
	end
	local poolDebug = Workspace:FindFirstChild("PoolDebug")
	if poolDebug == nil then
		local ok, folder = pcall(function()
			local f = Instance.new("Folder")
			f.Name = "PoolDebug"
			f.Parent = Workspace
			return f
		end)
		if not ok or folder == nil then
			return
		end
		poolDebug = folder
	end
	local stats = self:getStats()
	local values = {
		NearMs = stats.nearMs,
		GridCells = stats.gridCells,
		GridCellSizeNominal = stats.gridCellSizeNominal,
		GridCenterSpacing = stats.gridCenterSpacing,
		UpdateMs = stats.updateMs,
		GeoChunkMs = stats.geoChunkMs,
		GeoSnapshotMs = stats.geoSnapshotMs,
		ShadeMs = stats.shadeMs,
		UvMs = stats.uvMs,
		ShadeHz = stats.shadeHz,
		UvHz = stats.uvHz,
		SnapshotHz = stats.snapshotHz,
		SnapshotFrames = stats.snapshotFrames,
		SnapshotTime = stats.snapshotTime,
		SnapshotCommitTime = stats.snapshotCommitTime,
		SimulationSampleTime = stats.simulationSampleTime,
		SnapshotLeadMs = stats.snapshotLeadMs,
		OceanHoleFaces = stats.oceanHoleFaces,
		OceanFaceCount = stats.oceanFaceCount,
		CavePoolFound = stats.cavePoolFound,
		CaveMaskVersion = stats.caveMaskVersion,
		ActiveStageProfile = stats.activeStageProfile,
		OceanLookActive = stats.activeLookId,
		OceanRingCount = stats.oceanRingCount,
		OceanRingPlanCount = stats.oceanRingPlanCount,
		OceanEffectiveWaves = stats.oceanEffectiveWaves,
		OceanFilterMinWavelength = stats.oceanFilterMinWavelength,
		OceanRingVisibility = stats.oceanRingVisibility,
		OceanRingCadenceHz = stats.oceanRingCadenceHz,
		OceanRingSummary = stats.oceanRingSummary,
		OceanWaveIdentityHash = stats.oceanWaveIdentityHash,
		OceanWaveDebugHash = stats.oceanWaveDebugHash,
		OceanLightningPulse = stats.oceanLightningPulse,
	}
	local targets = { poolDebug, self.Folder }
	for i = 1, #targets do
		local inst = targets[i]
		if inst ~= nil then
			for k = 1, #DEFAULT_DIAG_ATTRS do
				local key = DEFAULT_DIAG_ATTRS[k]
				inst:SetAttribute(key, values[key])
			end
		end
	end
	self._lastDiagPublish = os.clock()
end

local function rebuildWaveArrayLayout(lod)
	local n = lod.vertCount
	local wx = table.create(n, 0)
	local wz = table.create(n, 0)
	local wy = table.create(n, 0)
	lod.stageDX = table.create(n, 0)
	lod.stageDZ = table.create(n, 0)
	lod.stageY = table.create(n, 0)
	lod.dispX = wx
	lod.dispZ = wz
	lod.dispY = wy
end

function OceanRenderer:_buildLOD(spec, folder)
	local OceanWaves = self.OceanWaves
	local Config = self.Config
	local cells = spec.cells
	-- Debug A/B profiling: Workspace.OceanDebugGridCells overrides the cell
	-- count before the mesh is built (e.g. 24 vs 28 vs 32). Unset = config.
	local gridOverride = tonumber(Workspace:GetAttribute("OceanDebugGridCells"))
	if gridOverride ~= nil and gridOverride == gridOverride then
		cells = math.clamp(math.floor(gridOverride), 8, 64)
	end
	local size = spec.size
	local half = size * 0.5
	local cellSize = size / cells
	local row = cells + 1
	local vertCount = row * row

	local waves = self.StormWaveSet.create(OceanWaves, Config, self.PresetName, self:_waveCreateOpts())
	if waves ~= nil then
		waves._stateSyncLocked = true
	end
	local originX, originZ = self.OriginX, self.OriginZ

	local baseX = table.create(vertCount)
	local baseZ = table.create(vertCount)
	local uvs = table.create(vertCount)
	local uvJX = table.create(vertCount, 0)
	local uvJZ = table.create(vertCount, 0)
	local baseU = table.create(vertCount, 0)
	local baseV = table.create(vertCount, 0)
	local positions = table.create(vertCount)
	local normals = table.create(vertCount)
	local colors = table.create(vertCount)
	local alphas = table.create(vertCount, 1)
	local foam = table.create(vertCount, 0)
	local wobble = table.create(vertCount, 0)
	local foamNoise = table.create(vertCount, 0)
	local foamLace1 = table.create(vertCount, 0)
	local foamLace2 = table.create(vertCount, 0)
	local detail = table.create(vertCount, 0)
	local cacheDX = table.create(vertCount, 0)
	local cacheDZ = table.create(vertCount, 0)
	local cacheY = table.create(vertCount, 0)
	local cacheNX = table.create(vertCount, 0)
	local cacheNY = table.create(vertCount, 1)
	local cacheNZ = table.create(vertCount, 0)
	local shoreDepth = table.create(vertCount, 1000)
	local shoreInfluence = table.create(vertCount, false)
	local regionBlend = table.create(vertCount, 1)
	local nbL = table.create(vertCount, 1)
	local nbR = table.create(vertCount, 1)
	local nbD = table.create(vertCount, 1)
	local nbU = table.create(vertCount, 1)
	local invBX = table.create(vertCount, 1)
	local invBZ = table.create(vertCount, 1)

	local warpAlpha = spec.warpAlpha
	if warpAlpha ~= nil then
		local w1, w3, w5 = warpParams(warpAlpha)
		local xs = table.create(row, 0)
		for ix = 0, cells do
			local ux = -1 + 2 * ix / cells
			xs[ix + 1] = half * warpEval(ux, w1, w3, w5)
		end
		local zs = table.create(row, 0)
		for iz = 0, cells do
			local uz = -1 + 2 * iz / cells
			zs[iz + 1] = half * warpEval(uz, w1, w3, w5)
		end
		for iz = 0, cells do
			local lz = zs[iz + 1]
			local base = iz * row
			for ix = 0, cells do
				local idx = base + ix + 1
				baseX[idx] = xs[ix + 1]
				baseZ[idx] = lz
			end
		end
	else
		for iz = 0, cells do
			local lz = -half + iz * cellSize
			for ix = 0, cells do
				local lx = -half + ix * cellSize
				local idx = iz * row + ix + 1
				baseX[idx] = lx
				baseZ[idx] = lz
			end
		end
	end

	for iz = 0, cells do
		local izD = if iz > 0 then iz - 1 else iz
		local izU = if iz < cells then iz + 1 else iz
		local rowBase = iz * row
		local rowD = izD * row
		local rowU = izU * row
		for ix = 0, cells do
			local ixL = if ix > 0 then ix - 1 else ix
			local ixR = if ix < cells then ix + 1 else ix
			local j = rowBase + ix + 1
			local jL = rowBase + ixL + 1
			local jR = rowBase + ixR + 1
			local jD = rowD + ix + 1
			local jU = rowU + ix + 1
			nbL[j], nbR[j], nbD[j], nbU[j] = jL, jR, jD, jU
			local bx = baseX[jR] - baseX[jL]
			local bz = baseZ[jU] - baseZ[jD]
			invBX[j] = 1 / (if bx > 1e-4 then bx else 1e-4)
			invBZ[j] = 1 / (if bz > 1e-4 then bz else 1e-4)
		end
	end

	-- Full ocean topology: 2 triangles per cell, stored in a fixed order so the
	-- cave mask can add/remove individual triangles without rebuilding vertices.
	local holeCells = spec.holeCells or 0
	local holeStart = floor((cells - holeCells) / 2)
	local holeEnd = holeStart + holeCells
	local triCorners = {}
	local baseHole = {}
	for iz = 0, cells - 1 do
		for ix = 0, cells - 1 do
			local inHole = holeCells > 0
				and ix >= holeStart and ix < holeEnd
				and iz >= holeStart and iz < holeEnd
			local a = iz * row + ix + 1
			local b = a + 1
			local c = a + row + 1
			local d = a + row
			triCorners[#triCorners + 1] = { a, c, b }
			baseHole[#baseHole + 1] = inHole
			triCorners[#triCorners + 1] = { a, d, c }
			baseHole[#baseHole + 1] = inHole
		end
	end
	local totalFaceCount = #triCorners

	-- Actual nearest-neighbour spacing at the warped-grid center (not size/cells).
	local mid = math.floor(cells * 0.5)
	local centerIdx = mid * row + mid + 1
	local centerX, centerZ = baseX[centerIdx], baseZ[centerIdx]
	local gridCenterSpacing = math.huge
	for _, ni in ipairs({
		mid * row + math.max(mid - 1, 0) + 1,
		mid * row + math.min(mid + 1, cells) + 1,
		math.max(mid - 1, 0) * row + mid + 1,
		math.min(mid + 1, cells) * row + mid + 1,
	}) do
		if ni ~= centerIdx then
			local dx = baseX[ni] - centerX
			local dz = baseZ[ni] - centerZ
			local d = math.sqrt(dx * dx + dz * dz)
			if d < gridCenterSpacing then
				gridCenterSpacing = d
			end
		end
	end
	if gridCenterSpacing == math.huge then
		gridCenterSpacing = 0
	end
	local lod = {
		spec = spec,
		originX = originX,
		originZ = originZ,
		baseX = baseX,
		baseZ = baseZ,
		uvJX = uvJX,
		uvJZ = uvJZ,
		baseU = baseU,
		baseV = baseV,
		fullPositions = positions,
		fullNormals = normals,
		fullColors = colors,
		fullUvs = uvs,
		foam = foam,
		wobble = wobble,
		foamNoise = foamNoise,
		foamLace1 = foamLace1,
		foamLace2 = foamLace2,
		detail = detail,
		cacheDX = cacheDX,
		cacheDZ = cacheDZ,
		cacheY = cacheY,
		cacheNX = cacheNX,
		cacheNY = cacheNY,
		cacheNZ = cacheNZ,
		shoreDepth = shoreDepth,
		shoreInfluence = shoreInfluence,
		regionBlend = regionBlend,
		regionAffected = false,
		nbL = nbL,
		nbR = nbR,
		nbD = nbD,
		nbU = nbU,
		invBX = invBX,
		invBZ = invBZ,
		scratch = OceanWaves.newSampleTable(),
		shoreCutoff = 0,
		vertCount = vertCount,
		cells = cells,
		cellSize = cellSize,
		gridCellSizeNominal = cellSize,
		gridCenterSpacing = gridCenterSpacing,
		row = row,
		half = half,
		warpAlpha = warpAlpha or 0,
		geoChunks = {},
		shadeSlices = {},
		snapshotActive = false,
		snapshotChunk = 0,
		snapshotTime = 0,
		lastCommitTime = 0,
		foamSum = 0,
		geoFullMs = 0,
		lastGeoFrameMs = 0,
		snapshotCostMs = 0,
		shadeSliceMs = 0,
		uvMs = 0,
		-- Topology + cave mask state
		triCorners = triCorners,
		baseHole = baseHole,
		totalFaceCount = totalFaceCount,
		triIncluded = table.create(totalFaceCount, false),
		triFaceIds = table.create(totalFaceCount, 0),
		faceCount = 0,
		holeFaceCount = totalFaceCount,
		maskLX = nil,
		maskLZ = nil,
		caveMaskVersion = 0,
		-- Measured diagnostics (real timestamps/costs/frequencies)
		snapshotStartTime = 0,
		snapshotCommitTime = 0,
		simulationSampleTime = 0,
		snapshotFrames = 1,
		snapshotHz = 0,
		lastCommitClock = 0,
		geoChunkMs = 0,
		geoCommitMs = 0,
		geoSnapshotMs = 0,
		shadeMs = 0,
		shadeHz = 0,
		uvHz = 0,
		lastShadeClock = 0,
		lastUvClock = 0,
		frameMs = 0,
		lastFrameMs = 0,
	}
	local filterCfg = self:_filterConfigForSpec(spec, gridCenterSpacing)
	lod.visualFilterCfg = filterCfg
	lod.filterWavelength = filterCfg.filterWavelength
	prepareWaveArrays(OceanWaves, lod, waves, filterCfg.filterWavelength, filterCfg)
	self:_refreshRingDiagnostics(lod)
	rebuildWaveArrayLayout(lod)
	self:_refreshRegionBlend(lod)

	local scratch = OceanWaves.newSampleTable()
	local keyX, keyY, keyZ = self.KeyX, self.KeyY, self.KeyZ
	local lut = self.RampLUT
	local hnScale = lod.invHeightScale
	local period = self.CausticCfg.TilePeriod or 70
	for j = 1, vertCount do
		local wx = originX + baseX[j]
		local wz = originZ + baseZ[j]
		OceanWaves.sampleInto(scratch, waves, wx, wz, 0)
		local regionAlpha = regionBlend[j]
		local dispX = (scratch.x - wx) * regionAlpha
		local dispZ = (scratch.z - wz) * regionAlpha
		local y = scratch.y * regionAlpha
		positions[j] = Vector3.new(baseX[j] + dispX, y + spec.lift, baseZ[j] + dispZ)
		local n = scratch.normal
		normals[j] = n
		cacheDX[j], cacheDZ[j], cacheY[j] = dispX, dispZ, y
		cacheNX[j], cacheNY[j], cacheNZ[j] = n.X, n.Y, n.Z
		lod.stageDX[j], lod.stageDZ[j], lod.stageY[j] = dispX, dispZ, y
		local hn = 0.5 + 0.5 * math.clamp(y * hnScale, -1, 1)
		local l = clamp01((n.X * keyX + n.Y * keyY + n.Z * keyZ) * 0.85 + 0.12)
		local t = clamp01(0.06 + 0.72 * hn + 0.36 * (l - 0.62))
		colors[j] = lut[1 + floor(t * 255)]
		uvs[j] = Vector2.new(wx / period, wz / period)
	end

	local mesh = AssetService:CreateEditableMesh()
	assert(mesh ~= nil, "StormOceanRenderer: CreateEditableMesh returned nil")
	lod.mesh = mesh
	local vertexIds = mesh:BatchAdd(Enum.MeshAttribute.Vertex, positions)
	local normalIds = mesh:BatchAdd(Enum.MeshAttribute.Normal, normals)
	local colorIds = mesh:BatchAdd(Enum.MeshAttribute.Color, colors, alphas)
	local uvIds = nil
	if spec.name == "OceanNear" then
		uvIds = mesh:BatchAdd(Enum.MeshAttribute.UV, uvs)
		lod.uvIds = uvIds
	end
	lod.vertexIds, lod.normalIds, lod.colorIds = vertexIds, normalIds, colorIds

	local included = self:_computeCaveMask(lod)
	self.CaveMaskVersion += 1
	lod.caveMaskVersion = self.CaveMaskVersion
	local triFaces = {}
	local activeTri = {}
	for t = 1, totalFaceCount do
		if included[t] then
			local ids = triCorners[t]
			triFaces[#triFaces + 1] = { vertexIds[ids[1]], vertexIds[ids[2]], vertexIds[ids[3]] }
			activeTri[#activeTri + 1] = t
		end
	end
	local faceIds = {}
	if #triFaces > 0 then
		faceIds = mesh:BatchAdd(Enum.MeshAttribute.Face, triFaces)
	else
		faceIds = {}
	end
	local cColors, cNormals, cUvs = {}, {}, {}
	for f = 1, #activeTri do
		local t = activeTri[f]
		local ids = triCorners[t]
		lod.triFaceIds[t] = faceIds[f] or 0
		lod.triIncluded[t] = true
		cColors[f] = { colorIds[ids[1]], colorIds[ids[2]], colorIds[ids[3]] }
		cNormals[f] = { normalIds[ids[1]], normalIds[ids[2]], normalIds[ids[3]] }
		if uvIds ~= nil then
			cUvs[f] = { uvIds[ids[1]], uvIds[ids[2]], uvIds[ids[3]] }
		end
	end
	if #faceIds > 0 then
		mesh:BatchSetFaceAttributes(faceIds, cColors)
		mesh:BatchSetFaceAttributes(faceIds, cNormals)
		if uvIds ~= nil then
			mesh:BatchSetFaceAttributes(faceIds, cUvs)
		end
	end
	lod.faceCount = #triFaces
	lod.holeFaceCount = totalFaceCount - #triFaces
	lod.triCount = #triFaces

	local meshPart = AssetService:CreateMeshPartAsync(Content.fromObject(mesh), {
		CollisionFidelity = Enum.CollisionFidelity.Default,
		RenderFidelity = Enum.RenderFidelity.Automatic,
	})
	meshPart.Name = spec.name
	meshPart.Anchored = true
	meshPart.CanCollide = false
	meshPart.CanQuery = false
	meshPart.CanTouch = false
	meshPart.CastShadow = false
	meshPart.Material = Enum.Material.SmoothPlastic
	meshPart.Color = Color3.fromRGB(255, 255, 255)
	meshPart.Reflectance = 0
	meshPart.Transparency = 0
	pcall(function()
		meshPart.DoubleSided = true
	end)
	meshPart.CFrame = CFrame.new(originX, spec.lift, originZ)
	meshPart.Parent = folder
	lod.meshPart = meshPart
	if spec.name == "OceanNear" then
		self:_applyLookTemplateToLOD(lod, self._lookTemplateInstance)
		-- Caustic look overlay: wave-following title-menu caustic line textures on
		-- the UV-equipped Near mesh. Hidden (Transparency=1) for all other looks.
		local causticCfg = self.CausticLines or {}
		if causticCfg.Enabled ~= false then
			local layers = {}
			local function addCausticLayer(name, assetId, color, transparency, speedU, speedV)
				if type(assetId) ~= "string" or assetId == "" then
					return
				end
				local tex = Instance.new("Texture")
				tex.Name = name
				tex.Face = Enum.NormalId.Top
				tex.Texture = assetId
				tex.StudsPerTileU = tonumber(causticCfg.TileStuds) or 44
				tex.StudsPerTileV = tonumber(causticCfg.TileStuds) or 44
				tex.OffsetStudsU = 0
				tex.OffsetStudsV = 0
				tex.Color3 = color or Color3.fromRGB(205, 222, 232)
				tex.Transparency = 1
				tex.Parent = meshPart
				layers[#layers + 1] = {
					texture = tex,
					spec = {
						Color = color,
						Transparency = transparency,
						ScrollSpeedU = speedU,
						ScrollSpeedV = speedV,
					},
				}
			end
			addCausticLayer(
				"CausticLines",
				causticCfg.PrimaryTextureAsset or "rbxassetid://121388592486030",
				causticCfg.Color,
				causticCfg.Transparency,
				causticCfg.ScrollSpeedU,
				causticCfg.ScrollSpeedV
			)
			if causticCfg.SecondaryEnabled ~= false then
				addCausticLayer(
					"CausticLinesB",
					causticCfg.SecondaryTextureAsset or "rbxassetid://100144539724164",
					causticCfg.SecondaryColor,
					causticCfg.SecondaryTransparency,
					causticCfg.SecondaryScrollSpeedU,
					causticCfg.SecondaryScrollSpeedV
				)
			end
			lod.causticLayers = layers
		end
	end

	-- Geometry chunks: contiguous vertex ranges evaluated spread over frames.
	local per = math.ceil(vertCount / GEO_CHUNKS)
	for ci = 1, GEO_CHUNKS do
		local a = (ci - 1) * per + 1
		local b = math.min(ci * per, vertCount)
		if a <= b then
			lod.geoChunks[#lod.geoChunks + 1] = { start = a, stop = b }
		end
	end
	-- Shade slices: small colour update batches (UVs update in one full pass).
	local perS = math.ceil(vertCount / SHADE_SLICES)
	for si = 1, SHADE_SLICES do
		local a = (si - 1) * perS + 1
		local b = math.min(si * perS, vertCount)
		if a <= b then
			lod.shadeSlices[#lod.shadeSlices + 1] = {
				start = a,
				stop = b,
				offset = a - 1,
				colorIds = sliceArray(colorIds, a, b),
				colors = sliceArray(colors, a, b),
			}
		end
	end
	lod.fullColors = table.create(#colorIds)
	lod.fullColorIds = colorIds

	self:_refreshStatic(lod)
	self.TotalVertices += vertCount
	self.TotalTriangles += lod.triCount
	return lod
end

-- Remap persistent foam when the snapped grid origin moves.
function OceanRenderer:_remapFoam(lod, newOx, newOz)
	local oldOx, oldOz = lod.originX, lod.originZ
	local dOx, dOz = newOx - oldOx, newOz - oldOz
	if dOx == 0 and dOz == 0 then return end
	local oldFoam = lod.foam
	local newFoam = table.create(#oldFoam, 0)
	local cells = lod.cells
	local row = cells + 1
	local half = lod.half
	local warp = lod.warpAlpha or 0
	local baseX, baseZ = lod.baseX, lod.baseZ
	local limit = half - 1e-3
	for j = 1, #oldFoam do
		local olx = baseX[j] + dOx
		local olz = baseZ[j] + dOz
		if olx > -limit and olx < limit and olz > -limit and olz < limit then
			local gx = invertWarpLocal(olx, half, warp, cells)
			local gz = invertWarpLocal(olz, half, warp, cells)
			local ix0 = math.clamp(floor(gx), 0, cells - 1)
			local iz0 = math.clamp(floor(gz), 0, cells - 1)
			local fx = math.clamp(gx - ix0, 0, 1)
			local fz = math.clamp(gz - iz0, 0, 1)
			local i00 = iz0 * row + ix0 + 1
			local i10 = i00 + 1
			local i01 = i00 + row
			local i11 = i01 + 1
			local f00, f10 = oldFoam[i00], oldFoam[i10]
			local f01, f11 = oldFoam[i01], oldFoam[i11]
			local top = f00 + (f10 - f00) * fx
			local bot = f01 + (f11 - f01) * fx
			newFoam[j] = top + (bot - top) * fz
		end
	end
	lod.foam = newFoam
end

function OceanRenderer:_setSharedOrigin(ox, oz)
	if self.OriginX == ox and self.OriginZ == oz then
		return
	end
	self:_remapFoam(self.LODs[1], ox, oz)
	self.OriginX, self.OriginZ = ox, oz
	for i = 1, #self.LODs do
		local lod = self.LODs[i]
		lod.originX, lod.originZ = ox, oz
		lod.meshPart.CFrame = CFrame.new(ox, lod.spec.lift or 0, oz)
		self:_refreshStatic(lod)
		-- Recenter moves the grid relative to the world-space cave pool.
		self:_refreshCaveMask(lod)
	end
end

-- ---------------------------------------------------------------------------
-- Snapshot geometry evaluation
-- ---------------------------------------------------------------------------
function OceanRenderer:_beginSnapshot(lod, time, framesToComplete)
	local ox, oz = lod.originX, lod.originZ
	local m = lod.waveCount
	local kdx, kdz = lod.kdx, lod.kdz
	local omegaScaled, phase, originPhase = lod.omegaScaled, lod.phase, lod.originPhase
	local frameDt = 1 / math.max(self.SmoothedFps, 18)
	local frames = math.max(1, framesToComplete or 1)
	-- Slight look-ahead so the snapshot commit lands near real time (half the
	-- frames needed to finish this snapshot).
	local evalTime = time + math.min(0.16, frameDt * frames * 0.5)
	lod.snapshotStartTime = time
	lod.simulationSampleTime = time
	lod.snapshotTime = evalTime
	for i = 1, m do
		originPhase[i] = phase[i] - omegaScaled[i] * evalTime + kdx[i] * ox + kdz[i] * oz
	end
	local pk = lod.pk
	if pk.count > 0 then
		local tScaled = evalTime * lod.timeScale
		for i = 1, pk.count do
			pk.constS[i] = pk.dx[i] * ox + pk.dz[i] * oz - pk.s0[i] - pk.cg[i] * (tScaled - pk.tRefScaled[i])
			pk.constU[i] = -pk.dz[i] * ox + pk.dx[i] * oz - pk.u0[i]
		end
	end
	lod.snapshotActive = true
	lod.snapshotChunk = 0
	lod.snapshotCostMs = 0
	lod.snapshotFrames = frames
end

function OceanRenderer:_evalGeometryChunk(lod, chunk)
	local startJ, stopJ = chunk.start, chunk.stop
	local baseX, baseZ = lod.baseX, lod.baseZ
	local stageDX, stageDZ, stageY = lod.stageDX, lod.stageDZ, lod.stageY
	for j = startJ, stopJ do
		stageDX[j] = 0.0
		stageDZ[j] = 0.0
		stageY[j] = 0.0
	end
	local m = lod.waveCount
	local kdx, kdz, amp, hdx, hdz = lod.kdx, lod.kdz, lod.amp, lod.hdx, lod.hdz
	local originPhase = lod.originPhase
	for i = 1, m do
		local kx_i, kz_i = kdx[i], kdz[i]
		local a_i, hx_i, hz_i = amp[i], hdx[i], hdz[i]
		local oph = originPhase[i]
		for j = startJ, stopJ do
			local th = kx_i * baseX[j] + kz_i * baseZ[j] + oph
			local cs = cos(th)
			stageDX[j] += hx_i * cs
			stageDZ[j] += hz_i * cs
			stageY[j] += a_i * sin(th)
		end
	end

	-- Localized rogue packet (own moving envelope + carrier).
	local pk = lod.pk
	for i = 1, pk.count do
		local dirX, dirZ = pk.dx[i], pk.dz[i]
		local wrapLen = pk.wrap[i]
		local invSA, invSC = pk.invSA[i], pk.invSC[i]
		local cS, cU = pk.constS[i], pk.constU[i]
		local kx_i, kz_i, oph = pk.kdx[i], pk.kdz[i], (pk.phase[i] - pk.omegaScaled[i] * lod.snapshotTime + pk.kdx[i] * lod.originX + pk.kdz[i] * lod.originZ)
		local a_i, hx_i, hz_i = pk.amp[i], pk.hdx[i], pk.hdz[i]
		local md, mr, mp = pk.md[i] or 0, pk.mr[i] or 0, pk.mp[i] or 0
		for j = startJ, stopJ do
			local lx, lz = baseX[j], baseZ[j]
			local s = dirX * lx + dirZ * lz + cS
			local u = -dirZ * lx + dirX * lz + cU
			local rel = s / wrapLen
			rel -= floor(rel)
			local sRel = (rel - 0.5) * wrapLen
			local a = sRel * invSA
			local b = u * invSC
			local d2 = a * a + b * b
			if d2 < 8.5 then
				local e = exp(-d2)
				if md ~= 0 and mr ~= 0 then
					e *= 1.0 + md * sin(mr * sRel + mp)
				end
				local th = kx_i * lx + kz_i * lz + oph
				local cs = cos(th)
				stageDX[j] += hx_i * e * cs
				stageDZ[j] += hz_i * e * cs
				stageY[j] += a_i * e * sin(th)
			end
		end
	end

	-- Exact shoal/dispersion response near the island.
	local shoreInfluence = lod.shoreInfluence
	local scratch = lod.scratch
	local waves = lod.waves
	local OceanWaves = self.OceanWaves
	local ox, oz = lod.originX, lod.originZ
	local evalTime = lod.snapshotTime
	for j = startJ, stopJ do
		if shoreInfluence[j] then
			local wx, wz = ox + baseX[j], oz + baseZ[j]
			OceanWaves.sampleInto(scratch, waves, wx, wz, evalTime)
			stageDX[j] = scratch.x - wx
			stageDZ[j] = scratch.z - wz
			stageY[j] = scratch.y
		end
	end

	-- Cave/ocean spatial transition: scale the entire Gerstner displacement
	-- by the shared region alpha (0 inside the cave -> flat y=0, 1 outside).
	local blend = lod.regionBlend
	if lod.regionAffected and chunk.regionAffected ~= false and blend ~= nil then
		for j = startJ, stopJ do
			local alpha = blend[j]
			if alpha < 1.0 then
				stageDX[j] *= alpha
				stageDZ[j] *= alpha
				stageY[j] *= alpha
			end
		end
	end
end

function OceanRenderer:_commitSnapshot(lod)
	local n = lod.vertCount
	local baseX, baseZ = lod.baseX, lod.baseZ
	local stageDX, stageDZ, stageY = lod.stageDX, lod.stageDZ, lod.stageY
	local positions, normals = lod.fullPositions, lod.fullNormals
	local cDX, cDZ, cY = lod.cacheDX, lod.cacheDZ, lod.cacheY
	local cNX, cNY, cNZ = lod.cacheNX, lod.cacheNY, lod.cacheNZ
	local foam = lod.foam
	local nbL, nbR, nbD, nbU = lod.nbL, lod.nbR, lod.nbD, lod.nbU
	local invBX, invBZ = lod.invBX, lod.invBZ
	local lift = lod.spec.lift or 0
	local invH = lod.invHeightScale
	local srcThresh, srcFalloff = lod.sourceFoamThreshold, lod.sourceFoamFalloff
	local foamBoost = self.FoamBoost * (self.StateFoam or 1.0)
	local debugFoam = self.DebugFoam and self.DebugFoamField ~= false
	local blend = lod.regionBlend
	local evalTime = lod.snapshotTime
	local commitClock = os.clock()
	local lastCommitClock = lod.lastCommitClock or 0
	if lastCommitClock > 0 and commitClock > lastCommitClock then
		local hz = 1 / (commitClock - lastCommitClock)
		lod.snapshotHz = if (lod.snapshotHz or 0) == 0 then hz else lod.snapshotHz * 0.85 + hz * 0.15
		self.SnapshotHz = lod.snapshotHz
	end
	lod.lastCommitClock = commitClock
	local commitTime = Workspace:GetServerTimeNow()
	lod.snapshotCommitTime = commitTime
	local elapsed = evalTime - lod.lastCommitTime
	if lod.lastCommitTime <= 0 or elapsed <= 0 or elapsed > 0.6 then
		elapsed = 1 / 15
	end
	lod.lastCommitTime = evalTime
	local decay = if debugFoam then exp(-elapsed / self.FoamDecay) else 0
	local foamSum = 0.0
	local invFalloff = 1 / srcFalloff

	for j = 1, n do
		local jL, jR, jD, jU = nbL[j], nbR[j], nbD[j], nbU[j]
		local ibx, ibz = invBX[j], invBZ[j]
		-- Full finite-difference tangent frame from the base-grid neighbours:
		--   tangentX = (1 + dXdx, yx, dZdx)
		--   tangentZ = (dXdz, yz, 1 + dZdz)
		--   normal   = tangentZ x tangentX (unit, +Y fallback)
		--   jac      = (1 + dXdx)(1 + dZdz) - dXdz*dZdx
		-- Negative J (compressed/folded crests) is preserved for foam; non-finite
		-- derivatives sanitize to a flat +Y frame inside computeVertexFrame.
		local yx = (stageY[jR] - stageY[jL]) * ibx
		local yz = (stageY[jU] - stageY[jD]) * ibz
		local dXdx = (stageDX[jR] - stageDX[jL]) * ibx
		local dZdx = (stageDZ[jR] - stageDZ[jL]) * ibx
		local dXdz = (stageDX[jU] - stageDX[jD]) * ibz
		local dZdz = (stageDZ[jU] - stageDZ[jD]) * ibz
		local nx, ny, nz, jac = OceanRenderer.computeVertexFrame(dXdx, yx, dZdx, dXdz, yz, dZdz)
		local y = stageY[j]

		positions[j] = Vector3.new(baseX[j] + stageDX[j], y + lift, baseZ[j] + stageDZ[j])
		normals[j] = Vector3.new(nx, ny, nz)
		cDX[j], cDZ[j], cY[j] = stageDX[j], stageDZ[j], y
		cNX[j], cNY[j], cNZ[j] = nx, ny, nz

		if debugFoam then
			local alpha = if blend ~= nil then blend[j] else 1.0
			local src = 0.0
			if jac < srcThresh then
				local ft = (srcThresh - jac) * invFalloff
				if ft > 1 then ft = 1 end
				src = ft * ft * (3 - 2 * ft)
			end
			local hNorm = y * invH
			local slopeMag = sqrt(yx * yx + yz * yz)
			local ct = (hNorm - 0.38) / 0.44
			local st = (slopeMag - 0.17) / 0.40
			if ct > 0 and st > 0 then
				if ct > 1 then ct = 1 end
				if st > 1 then st = 1 end
				ct = ct * ct * (3 - 2 * ct)
				st = st * st * (3 - 2 * st)
				local cs = ct * st * 0.87
				if cs > src then src = cs end
			end
			local f = foam[j] * decay * alpha
			local boosted = src * foamBoost * alpha
			if boosted > f then f = boosted end
			if alpha <= 0.0 then f = 0.0 end
			if f > 1 then f = 1 end
			foam[j] = f
			foamSum += f
		else
			foam[j] = 0
		end
	end
	lod.foamSum = foamSum
	lod.mesh:BatchSetValues(lod.vertexIds, positions)
	lod.mesh:BatchSetValues(lod.normalIds, normals)
	lod.snapshotActive = false
end

-- Evaluate every chunk and commit immediately (used on startup/recenter/preset).
function OceanRenderer:_fullSnapshot(lod, time)
	local t0 = os.clock()
	self:_beginSnapshot(lod, time, 1)
	for ci = 1, #lod.geoChunks do
		self:_evalGeometryChunk(lod, lod.geoChunks[ci])
	end
	self:_commitSnapshot(lod)
	local ms = (os.clock() - t0) * 1000
	lod.geoFullMs = if (lod.geoFullMs or 0) == 0 then ms else lod.geoFullMs * 0.8 + ms * 0.2
	lod.geoSnapshotMs = lod.geoFullMs
	lod.lastGeoFrameMs = ms
end

-- ---------------------------------------------------------------------------
-- Shading slice update (vertex colours) + full-table UV scroll pass
-- ---------------------------------------------------------------------------
function OceanRenderer:_applyCausticLook()
	local active = self.ActiveLookId == "Caustic"
	local cfg = self.CausticLines or {}
	for _, lod in ipairs(self.LODs or {}) do
		local layers = lod.causticLayers
		if layers ~= nil then
			for i = 1, #layers do
				local layer = layers[i]
				local tex = layer.texture
				if tex ~= nil and tex.Parent ~= nil then
					local spec = layer.spec
					pcall(function()
						tex.Transparency = if active then (tonumber(spec.Transparency) or 0.26) else 1
						tex.Color3 = spec.Color or Color3.fromRGB(205, 222, 232)
						tex.StudsPerTileU = cfg.TileStuds or 44
						tex.StudsPerTileV = cfg.TileStuds or 44
					end)
				end
			end
		end
	end
end

function OceanRenderer:_updateCausticLines(lod, animT)
	if self.ActiveLookId ~= "Caustic" then
		return
	end
	local layers = lod.causticLayers
	if layers == nil then
		return
	end
	local cfg = self.CausticLines or {}
	local hz = math.max(1, tonumber(cfg.UpdateHz) or 12)
	local now = os.clock()
	if now - (self._causticLineUpdateClock or -math.huge) < 1 / hz then
		return
	end
	self._causticLineUpdateClock = now
	local tile = math.max(1, tonumber(cfg.TileStuds) or 44)
	for i = 1, #layers do
		local layer = layers[i]
		local tex = layer.texture
		if tex ~= nil and tex.Parent ~= nil then
			local spec = layer.spec
			local u = (animT * (tonumber(spec.ScrollSpeedU) or 0.045)) % tile
			local v = (animT * (tonumber(spec.ScrollSpeedV) or -0.028)) % tile
			if u < 0 then u += tile end
			if v < 0 then v += tile end
			pcall(function()
				tex.OffsetStudsU = u
				tex.OffsetStudsV = v
			end)
		end
	end
end

function OceanRenderer:_updateUVAll(lod, animT)
	if lod.uvIds == nil or lod.baseU == nil or lod.baseV == nil then
		return
	end
	if self.CausticCfg.Enabled == false or self.DebugOverlays == false then
		return
	end
	local uvs = lod.fullUvs
	local baseU, baseV = lod.baseU, lod.baseV
	local scrollU = (animT * (self.CausticCfg.ScrollU or 0)) % 1
	local scrollV = (animT * (self.CausticCfg.ScrollV or 0)) % 1
	local n = lod.vertCount
	for j = 1, n do
		uvs[j] = Vector2.new(baseU[j] + scrollU, baseV[j] + scrollV)
	end
	lod.mesh:BatchSetValues(lod.uvIds, uvs)
	self:_updateCausticLines(lod, animT)
end

function OceanRenderer:_updateShadingSlice(lod, slice, time, camPos, targetColors, targetOffset)
	local spec = lod.spec
	local ox, oz = lod.originX, lod.originZ
	local baseX, baseZ = lod.baseX, lod.baseZ
	local cDX, cDZ, cY = lod.cacheDX, lod.cacheDZ, lod.cacheY
	local cNX, cNY, cNZ = lod.cacheNX, lod.cacheNY, lod.cacheNZ
	local foam = lod.foam
	local regionBlend = lod.regionBlend
	local colors = targetColors or slice.colors
	local baseOffset = targetOffset or 0
	local wobble, foamNoise = lod.wobble, lod.foamNoise
	local foamLace1, foamLace2 = lod.foamLace1, lod.foamLace2
	local detail = lod.detail
	local foamThresh, foamWidth = self.FoamRimThreshold, self.FoamRimWidth
	local foamOpacity = math.min(0.95, self.MaxFoamOpacity * (self.StateFoam or 1.0))
	local rampLUT, foamLUT = self.RampLUT, self.FoamLUT
	local keyX, keyY, keyZ = self.KeyX, self.KeyY, self.KeyZ
	local keyLen = sqrt(keyX * keyX + keyY * keyY + keyZ * keyZ)
	local kx, ky, kz = keyX / keyLen, keyY / keyLen, keyZ / keyLen
	local invHeightScale = lod.invHeightScale
	local lift = spec.lift
	local camX, camY, camZ = camPos.X, camPos.Y, camPos.Z
	local fresnelStrength = self.FresnelStrength
	local palette = self.ActivePalette or self.Config.Palette
	local fresnelColor = palette.Fresnel or self.Config.Palette.Fresnel
	local specularColor = palette.Specular or self.Config.Palette.Specular
	local specPower = self.SpecPower
	local specStrength = self.SpecStrength
	local specThreshold = math.clamp(self.SpecThreshold, 0.01, 0.99)
	local specCap = self.SpecCap or 0.18
	local specDenom = 1.0 / math.max(1e-4, 1.0 - specThreshold)
	local wDX, wDZ = self.WindX, self.WindZ
	local c2x, c2z = self.ChopX2, self.ChopZ2
	local c3x, c3z = self.ChopX3, self.ChopZ3
	local animT = time - self.DisplayEpoch
	local debugFoam = self.DebugFoam

	-- Reflection response controls (physical Fresnel + roughness glitter +
	-- local lightning pulse).  Weather/lighting owners remain the sole source
	-- of global lighting values; these only modulate water vertex shading.
	local reflections = self.Reflections or {}
	local reflectionsEnabled = reflections.Enabled ~= false
	local fresnelPhysicalBlend = reflections.FresnelPhysicalBlend or 1.0
	local glitterStrength = math.clamp(tonumber(reflections.GlitterStrength) or 0.16, 0, 1)
	local glitterBaseRoughness = tonumber(reflections.GlitterBaseRoughness) or 0.42
	local glitterRoughnessState = tonumber(reflections.GlitterRoughnessState) or 0.18
	local glitterCap = math.clamp(tonumber(reflections.GlitterCap) or 0.20, 0, 1)
	local stateFoam = self.StateFoam or 1.0
	local lightningPulseValue = self._lightningPulse or 0
	local boltDirX = self._lightningBoltDirX or 0
	local boltDirZ = self._lightningBoltDirZ or -1
	local lightningRange = tonumber(reflections.LightningRange) or 420
	local lightningSigma = tonumber(reflections.LightningSigma) or 190
	local lightningLocalBoost = tonumber(reflections.LightningLocalBoost) or 0.55
	local lightningLaneBoost = tonumber(reflections.LightningLaneBoost) or 0.25
	local cloudBlend = tonumber(reflections.LightningCloudLocalBlend) or 0.10

	local rawBolt = Workspace:GetAttribute("StormLightningFlash")
	local rawSheet = Workspace:GetAttribute("StormSheetFlash")
	local cloudFlash = (type(rawBolt) == "number" and rawBolt or 0)
		+ (type(rawSheet) == "number" and rawSheet or 0) * 0.55
	cloudFlash = math.clamp(cloudFlash, 0, 1.25)
	local flashColor = Color3.fromRGB(196, 218, 240)
	local hazeStart = self.HorizonHazeStart
	local hazeInvSpan = 1.0 / math.max(1.0, (self.HorizonHazeEnd - hazeStart))
	local hazeStrength = self.HorizonHazeStrength
	local hazeColor = self.HorizonHazeColor

	local startJ, stopJ = slice.start, slice.stop
	for j = startJ, stopJ do
		local localIndex = j - startJ + 1
		local lx, lz = baseX[j], baseZ[j]
		local dispX, dispZ, y = cDX[j], cDZ[j], cY[j]
		local ux, uy, uz = cNX[j], cNY[j], cNZ[j]
		local f = if debugFoam then foam[j] else 0.0
		local wx = ox + lx + dispX
		local wz = oz + lz + dispZ
		local regionAlpha = if regionBlend ~= nil then regionBlend[j] else 1.0

		local wa1 = wx * wDX + wz * wDZ
		local wc2 = wx * c2x + wz * c2z
		local wc3 = wx * c3x + wz * c3z
		local m1 = sin(wa1 * 0.34 - animT * 2.1) * regionAlpha
		local m2 = sin(wc2 * 0.57 + animT * 2.9 + 1.3) * regionAlpha
		local m3 = sin(wc3 * 0.64 - animT * 3.5 + 4.2) * regionAlpha
		local nux = ux - wDX * m1 * 0.060 - c2x * m2 * 0.045 - c3x * m3 * 0.026
		local nuz = uz - wDZ * m1 * 0.060 - c2z * m2 * 0.045 - c3z * m3 * 0.026
		local nuy = uy
		local ninv = 1.0 / sqrt(nux * nux + nuy * nuy + nuz * nuz)
		nux, nuy, nuz = nux * ninv, nuy * ninv, nuz * ninv

		local hn = 0.5 + 0.5 * math.clamp(y * invHeightScale, -1, 1)
		local ndl = nux * kx + nuy * ky + nuz * kz
		local light = clamp01(ndl * 0.85 + 0.12)
		local chop = m1 * 0.026 + m2 * 0.018 + m3 * 0.010
		local t = 0.16 + 0.62 * hn + 0.32 * (light - 0.55) + (wobble[j] + detail[j]) * regionAlpha + chop
		if t < 0 then t = 0 elseif t > 1 then t = 1 end
		local color = rampLUT[1 + floor(t * 255)]

		local vx, vy, vz = camX - wx, camY - (y + lift), camZ - wz
		local vlen = sqrt(vx * vx + vy * vy + vz * vz)
		if vlen > 1e-4 then
			vx, vy, vz = vx / vlen, vy / vlen, vz / vlen
			local ndv = clamp01(nux * vx + nuy * vy + nuz * vz)
			local fres = OceanRenderer.fresnelReflectionScalar(ndv, fresnelStrength, hn, fresnelPhysicalBlend)
			if fres > 0.002 then
				color = color:Lerp(fresnelColor, clamp01(fres))
			end

			-- Restrained Blinn-style wet highlight driven by config SpecPower/
			-- SpecStrength/SpecThreshold plus roughness-controlled physical
			-- glitter. DebugSpecular=false isolates the look highlight for A/B.
			local hx, hy, hz = vx + kx, vy + ky, vz + kz
			local hLen = sqrt(hx * hx + hy * hy + hz * hz)
			if hLen > 1e-4 then
				hx, hy, hz = hx / hLen, hy / hLen, hz / hLen
				local ndh = nux * hx + nuy * hy + nuz * hz
				if self.DebugSpecular ~= false and ndh > specThreshold then
					local spec = math.max(0, (ndh - specThreshold) * specDenom)
					spec = (spec ^ specPower) * specStrength
					if spec > 0.001 then
						color = color:Lerp(specularColor, math.min(spec, specCap))
					end
				end
				if reflectionsEnabled and glitterStrength > 0 then
					local roughness = math.clamp(
						glitterBaseRoughness + (stateFoam - 1.0) * glitterRoughnessState + (1.0 - hn) * 0.22,
						0.06,
						1.0
					)
					local g = OceanRenderer.glitterWeightScalar(
						nux, nuy, nuz,
						vx, vy, vz,
						kx, ky, kz,
						roughness,
						1.0
					) * glitterStrength
					if g > 0.002 then
						color = color:Lerp(specularColor, math.min(g, glitterCap))
					end
				end
			end
		end

		if f > foamThresh * 0.86 then
			local lace = foamLace1[j] * 0.62 + foamLace2[j] * 0.38
			local raw = (f - foamThresh + foamNoise[j] + lace * 0.16) / foamWidth
			if raw > 0 then
				if raw > 1 then raw = 1 end
				local fo = raw * raw * (3 - 2 * raw)
				local hole = clamp01(0.58 + 0.42 * (lace * 2.0) + 0.18 * (1 - f))
				fo *= 0.55 + 0.45 * hole
				if fo > 0.002 then
					local fi = 1 + floor(fo * 14.99)
					color = color:Lerp(foamLUT[fi], fo * foamOpacity)
				end
			end
		end
		if cloudFlash > 0.02 or lightningPulseValue > 0.02 then
			local lift = cloudFlash * cloudBlend * (0.22 + 0.14 * hn)
			if lightningPulseValue > 0.02 then
				local gain = OceanRenderer.lightningLocalGain(
					wx, wz, camX, camZ,
					boltDirX, boltDirZ,
					lightningRange, lightningSigma
				)
				if gain > 0.001 then
					local localLift = lightningPulseValue * gain * lightningLocalBoost * (0.30 + 0.22 * hn)
					local laneLift = lightningPulseValue * gain * lightningLaneBoost * (0.5 + 0.5 * hn) * math.max(0, nuy)
					lift += localLift + laneLift
				end
			end
			if lift > 0.004 then
				color = color:Lerp(flashColor, clamp01(lift))
			end
		end
		local hdx, hdz = wx - camX, wz - camZ
		local hDist = sqrt(hdx * hdx + hdz * hdz)
		if hDist > hazeStart then
			local hRaw = (hDist - hazeStart) * hazeInvSpan
			if hRaw > 1 then hRaw = 1 end
			local hAlpha = hRaw * hRaw * (3 - 2 * hRaw) * hazeStrength
			color = color:Lerp(hazeColor, hAlpha)
		end
		colors[baseOffset + localIndex] = color
	end

	if targetColors == nil then
		lod.mesh:BatchSetValues(slice.colorIds, colors)
	end
end

-- Single-batch full vertex-color refresh. Computing all vertices and calling
-- EditableMesh:BatchSetValues once is much cheaper than one call per slice.
function OceanRenderer:_updateShadingAll(lod, time, camPos)
	local full = lod.fullColors
	local slices = lod.shadeSlices
	for i = 1, #slices do
		local slice = slices[i]
		self:_updateShadingSlice(lod, slice, time, camPos, full, slice.offset)
	end
	lod.mesh:BatchSetValues(lod.fullColorIds, full)
end

function OceanRenderer:update(dt)
	if not self.Running then
		return
	end
	if self.Paused or Workspace:GetAttribute("OceanDebugPauseRenderer") == true then
		return
	end
	local cam = Workspace.CurrentCamera
	if cam == nil then
		return
	end
	debug.profilebegin("StormOcean.Update")
	self.FrameCounter += 1
	-- The gate plane may stream in after the renderer starts; re-read it
	-- occasionally and rebuild the cached per-vertex region alpha if moved.
	if self.FrameCounter % 60 == 0 or self.FrameCounter == 1 then
		if self:_refreshRegionGate() then
			for i = 1, #self.LODs do
				self:_refreshRegionBlend(self.LODs[i])
			end
		end
	end
	if dt > 0 then
		self.SmoothedFps = self.SmoothedFps * 0.92 + (1 / dt) * 0.08
	end
	local frameDt = if dt ~= nil and dt > 0 then math.clamp(dt, 0.001, 0.25) else 1 / math.max(self.SmoothedFps, 20)
	local frameMs = frameDt * 1000
	local budgetMs = math.clamp(frameMs * FRAME_BUDGET_SHARE, MIN_FRAME_BUDGET_MS, MAX_FRAME_BUDGET_MS)
	local t0 = os.clock()
	local time = Workspace:GetServerTimeNow()
	-- Key light: live sun direction cached at a low cadence (0.5 s default).
	self._sunAccum = (self._sunAccum or 0) + frameDt
	if self._sunAccum >= self._sunInterval then
		self._sunAccum = 0
		self:_refreshSunDirection()
	end
	-- Live wind heading drives UV rotation/detail orientation on squall shifts.
	self:_updateLiveWind(frameDt)
	-- Smooth 1.2 s material transition between ocean looks (LUT + scalars).
	self:_updateLookBlend(frameDt)
	-- Weather stage palette: replicated director stage drives a ~1 s visual
	-- blend on the existing shade cadence; never touches wave physics/mesh.
	self._stagePollAccum = (self._stagePollAccum or 0) + frameDt
	if self._stagePollAccum >= STAGE_POLL_INTERVAL then
		self._stagePollAccum = 0
		self:_pollWeatherStage()
	end
	self:_advanceStageBlend(frameDt)
	if self.SeaStateController ~= nil and type(self.SeaStateController.update) == "function" then
		pcall(self.SeaStateController.update, time)
	end
	for i = 1, #self.LODs do
		local lod = self.LODs[i]
		lod.simulationSampleTime = time
		self:_syncSeaState(lod, time, false)
	end
	-- Canonical local reconstruction: pick up replicated OceanWave* snapshot
	-- attributes at a bounded cadence (never a client authority).
	if self:_pollOceanIdentity(frameDt) then
		-- applyOceanIdentity refreshed snapshots and colour slices.
	end
	if self._stateDirty and os.clock() - (self._lastStatePublish or 0) > 0.35 then
		self._stateDirty = false
		self._lastStatePublish = os.clock()
		self:_publishWaveStats()
	end
	-- Live cave pool poll: cheap CFrame/Size compare, hierarchy search only when
	-- missing/destroyed.  Mask rebuilds on recenter or pool CFrame/Size change.
	local poolChanged = self:_updateCavePool(frameDt)
	local camPos = cam.CFrame.Position
	local recentered = false
	if abs(camPos.X - self.OriginX) > self.SharedRecenter or abs(camPos.Z - self.OriginZ) > self.SharedRecenter then
		self:_setSharedOrigin(gridCellOrigin(camPos.X, self.OriginSnap), gridCellOrigin(camPos.Z, self.OriginSnap))
		for i = 1, #self.LODs do
			self:_fullSnapshot(self.LODs[i], time)
		end
		recentered = true
	elseif poolChanged then
		for i = 1, #self.LODs do
			self:_refreshCaveMask(self.LODs[i])
		end
	end

	local rawBolt = Workspace:GetAttribute("StormLightningFlash")
	local rawSheet = Workspace:GetAttribute("StormSheetFlash")
	local rawBeam = Workspace:GetAttribute("StormLightningBoltFlash")
	local cloudFlash = (type(rawBolt) == "number" and rawBolt or 0) + (type(rawSheet) == "number" and rawSheet or 0) * 0.55
	local boltFlash = if type(rawBeam) == "number" then rawBeam else 0
	local flashNow = cloudFlash + boltFlash
	-- Lightning reflection pulse: immediate attack, short exponential tail so
	-- the water glint lingers briefly after the flash without a global tint.
	self._lightningPulse = OceanRenderer.lightningPulse(
		self._lightningPulse or 0,
		boltFlash + cloudFlash * 0.35,
		frameDt,
		self.Reflections.LightningPulseDecaySeconds
	)
	local boltDir = Workspace:GetAttribute("StormLightningBoltDir")
	if typeof(boltDir) == "Vector3" then
		local dm = math.sqrt(boltDir.X * boltDir.X + boltDir.Z * boltDir.Z)
		if dm > 1e-4 then
			self._lightningBoltDirX = boltDir.X / dm
			self._lightningBoltDirZ = boltDir.Z / dm
		end
	end
	local flashing = flashNow > 0.02 or (self._lastFlash or 0) > 0.02 or (self._lightningPulse or 0) > 0.02
	self._lastFlash = flashNow

	-- Time-based cadence (TargetUvHz=13 / TargetShadeHz=10) with capped
	-- catch-up; lightning refresh stays immediate every frame.
	local uvAccum, uvDue = OceanRenderer.stepCadence(self.UvAccum, frameDt, TARGET_UV_HZ, CADENCE_MAX_CATCH_UP)
	local shadeAccum, shadeDue = OceanRenderer.stepCadence(self.ShadeAccum, frameDt, TARGET_SHADE_HZ, CADENCE_MAX_CATCH_UP)
	if flashing then
		uvDue = true
		shadeDue = true
		uvAccum = 0
		shadeAccum = 0
	end
	self.UvAccum, self.ShadeAccum = uvAccum, shadeAccum

	-- Rebuild the compact ramp/foam LUTs on the existing shade cadence while
	-- a weather-stage transition (or look change) is pending.
	if shadeDue and (self._paletteDirty or self.StageBlend < 1) then
		self:_refreshPaletteLUTs()
	end

	for i = 1, #self.LODs do
		local lod = self.LODs[i]
		local lodStart = os.clock()
		local chunks = lod.geoChunks
		local nChunks = #chunks
		if not recentered and nChunks > 0 then
			local g0 = os.clock()
			if not lod.snapshotActive then
				local fullMs = lod.geoFullMs or 0
				local framesWanted = 1
				-- Full per-frame geometry by default (smooth motion).  Only
				-- spread across 2+ frames when the measured full snapshot
				-- exceeds this frame's budget (e.g. high refresh rates).
				if nChunks > 1 and fullMs > 0 and fullMs > budgetMs then
					framesWanted = math.clamp(math.ceil(fullMs / math.max(budgetMs, 0.1)), 2, nChunks)
				end
				local chunksPerFrame = math.ceil(nChunks / framesWanted)
				lod.snapshotChunksPerFrame = chunksPerFrame
				self:_beginSnapshot(lod, time, math.ceil(nChunks / chunksPerFrame))
			end
			local perFrame = lod.snapshotChunksPerFrame or nChunks
			local chunkStart = os.clock()
			for _ = 1, perFrame do
				local ci = lod.snapshotChunk + 1
				if ci <= nChunks then
					lod.snapshotChunk = ci
					self:_evalGeometryChunk(lod, chunks[ci])
				end
			end
			local chunkMs = (os.clock() - chunkStart) * 1000
			lod.geoChunkMs = if (lod.geoChunkMs or 0) == 0 then chunkMs else lod.geoChunkMs * 0.85 + chunkMs * 0.15
			local committed = false
			if lod.snapshotChunk >= nChunks then
				local c0 = os.clock()
				debug.profilebegin("StormOcean.GeometryCommit")
				self:_commitSnapshot(lod)
				debug.profileend()
				local commitMs = (os.clock() - c0) * 1000
				lod.geoCommitMs = if (lod.geoCommitMs or 0) == 0 then commitMs else lod.geoCommitMs * 0.85 + commitMs * 0.15
				committed = true
			end
			local gm = (os.clock() - g0) * 1000
			lod.lastGeoFrameMs = gm
			lod.snapshotCostMs = (lod.snapshotCostMs or 0) + gm
			if committed then
				local totalMs = lod.snapshotCostMs
				lod.snapshotCostMs = 0
				lod.geoFullMs = if (lod.geoFullMs or 0) == 0 then totalMs else lod.geoFullMs * 0.8 + totalMs * 0.2
				lod.geoSnapshotMs = lod.geoFullMs
			end
			lod.geoMs = if (lod.geoMs or 0) == 0 then gm else lod.geoMs * 0.85 + gm * 0.15
			lod.lastMs = gm
		end

		-- UV scroll: time-based full-table pass at TargetUvHz (13 Hz), immediate
		-- during lightning; precomputed rotated base UVs keep this a single batch.
		local animT = time - self.DisplayEpoch
		if uvDue and lod.uvIds ~= nil and self.CausticCfg.Enabled ~= false and self.DebugOverlays ~= false then
			local u0 = os.clock()
			self:_updateUVAll(lod, animT)
			local uvMs = (os.clock() - u0) * 1000
			lod.uvMs = if (lod.uvMs or 0) == 0 then uvMs else lod.uvMs * 0.85 + uvMs * 0.15
			local lastUv = lod.lastUvClock or 0
			if lastUv > 0 and u0 > lastUv then
				local hz = 1 / (u0 - lastUv)
				lod.uvHz = if (lod.uvHz or 0) == 0 then hz else lod.uvHz * 0.85 + hz * 0.15
				self.UvHz = lod.uvHz
			end
			lod.lastUvClock = u0
		end

		-- Full vertex-colour refresh in ONE EditableMesh batch at TargetShadeHz
		-- (10 Hz), every frame during lightning. BatchSetValues is call-bound.
		local slices = lod.shadeSlices
		local nS = #slices
		if nS > 0 and shadeDue then
			local s0 = os.clock()
			debug.profilebegin("StormOcean.ShadeAll")
			self:_updateShadingAll(lod, time, camPos)
			debug.profileend()
			lod.shadeSlicesPerFrame = nS
			local sm = (os.clock() - s0) * 1000
			lod.shadeMs = if (lod.shadeMs or 0) == 0 then sm else lod.shadeMs * 0.85 + sm * 0.15
			lod.shadeSliceMs = sm / math.max(nS, 1)
			local lastShade = lod.lastShadeClock or 0
			if lastShade > 0 and s0 > lastShade then
				local hz = 1 / (s0 - lastShade)
				lod.shadeHz = if (lod.shadeHz or 0) == 0 then hz else lod.shadeHz * 0.85 + hz * 0.15
				self.ShadeHz = lod.shadeHz
			end
			lod.lastShadeClock = s0
		end
		local lodMs = (os.clock() - lodStart) * 1000
		lod.lastFrameMs = lodMs
		lod.frameMs = if (lod.frameMs or 0) == 0 then lodMs else lod.frameMs * 0.85 + lodMs * 0.15
	end

	if self.FrameCounter % 120 == 0 then
		self:_publishWaveStats()
	end

	local ms = (os.clock() - t0) * 1000
	self.LastUpdateMs = ms
	self.SmoothedUpdateMs = if self.SmoothedUpdateMs == 0 then ms else self.SmoothedUpdateMs * 0.9 + ms * 0.1
	self._diagAccum = (self._diagAccum or 0) + frameDt
	if self._diagAccum >= DIAG_PUBLISH_INTERVAL then
		self._diagAccum = 0
		self:_publishDiagnostics()
	end
	if self.OnAfterUpdate ~= nil then
		self.OnAfterUpdate(self, time, dt)
	end
	debug.profileend()
end

function OceanRenderer:start()
	if self.Running then
		return
	end
	self.Running = true
	self.DisplayEpoch = Workspace:GetServerTimeNow()
	self:_refreshRegionGate()
	local exteriorFolder = ensureRevealVisualFolder()
	self.VisualFolder = exteriorFolder
	local folder = Instance.new("Folder")
	folder.Name = "StormOceanClient"
	folder.Parent = exteriorFolder or Workspace
	self.Folder = folder
	local cam = Workspace.CurrentCamera
	local camPos = if cam ~= nil then cam.CFrame.Position else Vector3.zero
	self.OriginX = gridCellOrigin(camPos.X, self.OriginSnap)
	self.OriginZ = gridCellOrigin(camPos.Z, self.OriginSnap)
	-- Resolve the live cave still pool before building initial topology so
	-- excluded triangles never enter the mesh in the first place.
	self._poolSearchAccum = POOL_SEARCH_INTERVAL
	self:_updateCavePool(0)
	-- Initial visual state: live sun key light, current director stage palette
	-- (immediate, no start pop), active look composition and QA attributes.
	local okStage, rawStage = pcall(function()
		return Workspace:GetAttribute("StormWeatherStage")
	end)
	self:_refreshSunDirection()
	self:_resolveLookTemplate(self.ActiveLookId)
	self:_setStage(if okStage and rawStage ~= nil then rawStage else self.Config.VisualStageDefault, true)
	self:_refreshPaletteLUTs()
	self:_publishVisualState()
	local specs = if self.Mobile then self.Config.MobileLODs else self.Config.LODs
	for i = 1, #specs do
		self.LODs[i] = self:_buildLOD(specs[i], folder)
	end
	self:_applyCausticLook()
	local now = Workspace:GetServerTimeNow()
	local animStart = now - self.DisplayEpoch
	for i = 1, #self.LODs do
		local lod = self.LODs[i]
		self:_syncSeaState(lod, now, true)
		self:_fullSnapshot(lod, now)
		for si = 1, #lod.shadeSlices do
			self:_updateShadingSlice(lod, lod.shadeSlices[si], now, camPos)
		end
		self:_updateUVAll(lod, animStart)
	end
	self:_publishWaveStats()
	self:_refreshRingDiagnostics(self.LODs[1])
	self:_publishWaveIdentity()
	self:_publishDiagnostics()
	self.Connections[#self.Connections + 1] = RunService.RenderStepped:Connect(function(dt)
		self:update(dt)
	end)
end

function OceanRenderer:stop()
	if not self.Running then
		return
	end
	self.Running = false
	for i = 1, #self.Connections do
		self.Connections[i]:Disconnect()
	end
	self.Connections = {}
	for i = 1, #self.LODs do
		local lod = self.LODs[i]
		if lod.meshPart ~= nil then lod.meshPart:Destroy() end
		if lod.mesh ~= nil then lod.mesh:Destroy() end
	end
	self.LODs = {}
	if self.Folder ~= nil then
		self.Folder:Destroy()
		self.Folder = nil
	end
	self.VisualFolder = nil
end

function OceanRenderer:getPreset()
	return self.PresetName
end

function OceanRenderer:setPreset(presetName, opts)
	presetName = presetName or "stormy"
	local validPreset = self.Config.PresetOverrides == nil or self.Config.PresetOverrides[presetName] ~= nil
	if not validPreset then
		return false
	end
	local optsTable = if type(opts) == "table" then opts else {}
	local identity = self.WaveIdentity or OceanRenderer.normalizeWaveIdentity(nil, {
		Seed = self.Config.Seed or 74021,
		Epoch = 0,
		Preset = presetName,
	})
	local mergedIdentity = OceanRenderer.normalizeWaveIdentity(optsTable, {
		Seed = identity.Seed,
		Epoch = identity.Epoch,
		Preset = presetName,
		PresetRevision = identity.PresetRevision,
		ConfigVersion = identity.ConfigVersion,
	})
	mergedIdentity.Preset = presetName
	if self.PresetName == presetName
		and self.WaveIdentity ~= nil
		and mergedIdentity.Seed == self.WaveIdentity.Seed
		and mergedIdentity.Epoch == self.WaveIdentity.Epoch
		and mergedIdentity.PresetRevision == self.WaveIdentity.PresetRevision
		and mergedIdentity.ConfigVersion == self.WaveIdentity.ConfigVersion then
		return false
	end
	self.PresetName = presetName
	self.WaveIdentity = mergedIdentity
	local presetCfg = self.Config.PresetOverrides and self.Config.PresetOverrides[presetName]
	self.PresetMaxFoam = (presetCfg and presetCfg.maxFoamOpacity) or self.Config.MaxFoamOpacity
	self.MaxFoamOpacity = self.PresetMaxFoam
	-- Preserve the active look's foam appearance over the new preset baseline.
	self:_applyLookScalars(self.LookProfile)
	if not self.Running then
		self:_publishWaveIdentity()
		return true
	end
	local OceanWaves = self.OceanWaves
	local cam = Workspace.CurrentCamera
	local camPos = if cam ~= nil then cam.CFrame.Position else Vector3.zero
	local now = Workspace:GetServerTimeNow()
	for i = 1, #self.LODs do
		local lod = self.LODs[i]
		local fc = lod.visualFilterCfg or self:_filterConfigForSpec(lod.spec, lod.gridCenterSpacing or lod.cellSize)
		lod.visualFilterCfg = fc
		lod.filterWavelength = fc.filterWavelength
		local waves = self.StormWaveSet.create(OceanWaves, self.Config, presetName, self:_waveCreateOpts())
		if waves ~= nil then
			waves._stateSyncLocked = true
		end
		prepareWaveArrays(OceanWaves, lod, waves, fc.filterWavelength, fc)
		lod.stateVersion = -1
		self:_syncSeaState(lod, now, true)
		local foam = lod.foam
		for j = 1, lod.vertCount do
			foam[j] = 0
		end
		self:_refreshStatic(lod)
		self:_fullSnapshot(lod, now)
		for si = 1, #lod.shadeSlices do
			self:_updateShadingSlice(lod, lod.shadeSlices[si], now, camPos)
		end
		self:_updateUVAll(lod, now - self.DisplayEpoch)
		lod.geoFullMs = 0
		lod.snapshotChunksPerFrame = nil
		lod.shadeSliceMs = 0
	end
	self:_refreshRingDiagnostics(self.LODs[1])
	self:_publishWaveStats()
	self:_publishWaveIdentity()
	return true
end

function OceanRenderer:verifySampler(samples)
	-- Visual-ring contract check: compare the filtered fast arrays against an
	-- independent direct evaluation of the SAME filtered reference weights.
	-- Physics sampler parity (unfiltered OceanWaves vs server) is checked
	-- separately; a filtered visual surface is not expected to equal the full
	-- physical field.
	samples = samples or 48
	local lod = self.LODs[1]
	if lod == nil then
		return { ok = false }
	end
	local OceanWaves = self.OceanWaves
	local time = Workspace:GetServerTimeNow()
	self:_syncSeaState(lod, time, true)
	local m = lod.waveCount
	local kdx, kdz, amp, hdx, hdz = lod.kdx, lod.kdz, lod.amp, lod.hdx, lod.hdz
	local omegaScaled, phase = lod.omegaScaled, lod.phase
	local ox, oz = lod.originX, lod.originZ
	local originPhase = table.create(m, 0)
	for i = 1, m do
		originPhase[i] = phase[i] - omegaScaled[i] * time + kdx[i] * ox + kdz[i] * oz
	end
	local pk = lod.pk
	local tScaled = time * lod.timeScale
	local pkConstS, pkConstU = table.create(pk.count, 0), table.create(pk.count, 0)
	for i = 1, pk.count do
		pkConstS[i] = pk.dx[i] * ox + pk.dz[i] * oz - pk.s0[i] - pk.cg[i] * (tScaled - pk.tRefScaled[i])
		pkConstU[i] = -pk.dz[i] * ox + pk.dx[i] * oz - pk.u0[i]
	end

	-- Independent filtered reference arrays from the physical wave list.
	local refWaves = OceanWaves.listWaves(lod.waves)
	local weights = lod.componentWeights or {}
	local rkdx, rkdz, ramp, rhdx, rhdz, romega, rphase = {}, {}, {}, {}, {}, {}, {}
	local rpk = { count = 0, dx = {}, dz = {}, amp = {}, hdx = {}, hdz = {}, kdx = {}, kdz = {}, omega = {}, phase = {}, s0 = {}, u0 = {}, cg = {}, invSA = {}, invSC = {}, wrap = {}, tRef = {}, md = {}, mr = {}, mp = {} }
	local rcount = 0
	for i = 1, #refWaves do
		local w = refWaves[i]
		local weight = weights[i] or 1.0
		local use = weight > 1.0e-4 and w.amplitude * weight > 1.0e-6 and w.steepness * weight > 0
		if use then
			local k = w.wavenumber
			local a, st = w.amplitude * weight, w.steepness * weight
			local horiz = st / k
			if w.packet ~= nil then
				local n = rpk.count + 1
				local p = w.packet
				rpk.count = n
				rpk.dx[n], rpk.dz[n] = w.directionX, w.directionZ
				rpk.amp[n] = a
				rpk.hdx[n], rpk.hdz[n] = horiz * w.directionX, horiz * w.directionZ
				rpk.kdx[n], rpk.kdz[n] = k * w.directionX, k * w.directionZ
				rpk.omega[n] = w.angularFrequency * lod.timeScale
				rpk.phase[n] = w.phase + (w.phaseCorrection or 0)
				rpk.s0[n], rpk.u0[n] = p.s0, p.u0
				rpk.cg[n] = p.groupSpeed
				rpk.invSA[n] = 1.0 / math.max(p.sigmaAlong, 1.0)
				rpk.invSC[n] = 1.0 / math.max(p.sigmaCross, 1.0)
				rpk.wrap[n] = math.max(p.wrapLength, 1.0)
				rpk.tRef[n] = (p.referenceTime or 0.0) * lod.timeScale
				rpk.md[n], rpk.mr[n], rpk.mp[n] = p.modDepth or 0, p.modRate or 0, p.modPhase or 0
			else
				rcount += 1
				rkdx[rcount], rkdz[rcount] = k * w.directionX, k * w.directionZ
				ramp[rcount] = a
				rhdx[rcount], rhdz[rcount] = horiz * w.directionX, horiz * w.directionZ
				romega[rcount] = w.angularFrequency * lod.timeScale
				rphase[rcount] = w.phase + (w.phaseCorrection or 0)
					+ k * (w.directionX * ox + w.directionZ * oz)
			end
		end
	end

	local maxPosErr, maxNormalErr, maxJErr, maxFoamErr = 0, 0, 0, 0
	local state = 1234567
	local half = lod.half - 2
	local checked = 0
	local attempts = 0
	local cutoff = (lod.shoreCutoff or 0) + 2
	local srcThreshold = lod.sourceFoamThreshold or 0.64
	local srcFalloff = math.max(lod.sourceFoamFalloff or 0.28, 1.0e-4)
	while checked < samples and attempts < samples * 8 do
		attempts += 1
		state = (state * 1664525 + 1013904223) % 4294967296
		local lx = ((state / 4294967296) * 2 - 1) * half
		state = (state * 1664525 + 1013904223) % 4294967296
		local lz = ((state / 4294967296) * 2 - 1) * half
		local wx, wz = ox + lx, oz + lz
		if cutoff > 0 and self.StormWaveSet.depthAt(self.Config, wx, wz) < cutoff then
			continue
		end
		local regionAlpha = self:_regionBlendAt(wx, wz)
		if regionAlpha < 0.999 then
			continue
		end
		checked += 1

		-- Direct filtered reference evaluation.
		local refDispX, refDispZ, refY = 0, 0, 0
		local refYx, refYz, refDXdx, refDXdz, refDZdx, refDZdz = 0, 0, 0, 0, 0, 0
		for i = 1, rcount do
			local th = rkdx[i] * lx + rkdz[i] * lz + rphase[i] - romega[i] * time
			local cs, sn = cos(th), sin(th)
			local hx, hz, a = rhdx[i], rhdz[i], ramp[i]
			refDispX += hx * cs
			refDispZ += hz * cs
			refY += a * sn
			refYx += a * rkdx[i] * cs
			refYz += a * rkdz[i] * cs
			refDXdx -= hx * rkdx[i] * sn
			refDXdz -= hx * rkdz[i] * sn
			refDZdx -= hz * rkdx[i] * sn
			refDZdz -= hz * rkdz[i] * sn
		end
		for i = 1, rpk.count do
			local dirX, dirZ = rpk.dx[i], rpk.dz[i]
			local wrapLen = rpk.wrap[i]
			local s = dirX * lx + dirZ * lz - rpk.s0[i] - rpk.cg[i] * (tScaled - rpk.tRef[i])
			local u = -dirZ * lx + dirX * lz - rpk.u0[i]
			local rel = s / wrapLen
			rel -= floor(rel)
			local sRel = (rel - 0.5) * wrapLen
			local invSA, invSC = rpk.invSA[i], rpk.invSC[i]
			local a = sRel * invSA
			local b = u * invSC
			local baseEnv = exp(-(a * a + b * b))
			local md, mr, mp = rpk.md[i], rpk.mr[i], rpk.mp[i]
			local mod, dModDs = 1.0, 0.0
			if md ~= 0 and mr ~= 0 then
				local arg = mr * sRel + mp
				mod = 1.0 + md * sin(arg)
				dModDs = md * mr * cos(arg)
			end
			local e = baseEnv * mod
			local kx_i, kz_i = rpk.kdx[i], rpk.kdz[i]
			local pkPhase = rpk.phase[i] - rpk.omega[i] * time + kx_i * ox + kz_i * oz
			local th = kx_i * lx + kz_i * lz + pkPhase
			local cs, sn = cos(th), sin(th)
			local hx, hz, ampPk = rpk.hdx[i], rpk.hdz[i], rpk.amp[i]
			local da_dx, da_dz = dirX * invSA, dirZ * invSA
			local db_dx, db_dz = -dirZ * invSC, dirX * invSC
			local dBase_dx = -2 * baseEnv * (a * da_dx + b * db_dx)
			local dBase_dz = -2 * baseEnv * (a * da_dz + b * db_dz)
			local dMod_dx, dMod_dz = dModDs * dirX, dModDs * dirZ
			local de_dx = dBase_dx * mod + baseEnv * dMod_dx
			local de_dz = dBase_dz * mod + baseEnv * dMod_dz
			refDispX += hx * e * cs
			refDispZ += hz * e * cs
			refY += ampPk * e * sn
			local dcos_dx, dcos_dz = -sn * kx_i, -sn * kz_i
			local dsin_dx, dsin_dz = cs * kx_i, cs * kz_i
			refDXdx += hx * (de_dx * cs + e * dcos_dx)
			refDXdz += hx * (de_dz * cs + e * dcos_dz)
			refDZdx += hz * (de_dx * cs + e * dcos_dx)
			refDZdz += hz * (de_dz * cs + e * dcos_dz)
			refYx += ampPk * (de_dx * sn + e * dsin_dx)
			refYz += ampPk * (de_dz * sn + e * dsin_dz)
		end

		local dispX, dispZ, y = 0, 0, 0
		local yx, yz, dXdx, dXdz, dZdx, dZdz = 0, 0, 0, 0, 0, 0
		for i = 1, m do
			local th = kdx[i] * lx + kdz[i] * lz + originPhase[i]
			local cs, sn = cos(th), sin(th)
			local hx, hz, a = hdx[i], hdz[i], amp[i]
			dispX += hx * cs
			dispZ += hz * cs
			y += a * sn
			yx += a * kdx[i] * cs
			yz += a * kdz[i] * cs
			dXdx -= hx * kdx[i] * sn
			dXdz -= hx * kdz[i] * sn
			dZdx -= hz * kdx[i] * sn
			dZdz -= hz * kdz[i] * sn
		end
		for i = 1, pk.count do
			local dirX, dirZ = pk.dx[i], pk.dz[i]
			local s = dirX * lx + dirZ * lz + pkConstS[i]
			local u = -dirZ * lx + dirX * lz + pkConstU[i]
			local wrapLen = pk.wrap[i]
			local rel = s / wrapLen
			rel -= floor(rel)
			local sRel = (rel - 0.5) * wrapLen
			local invSA, invSC = pk.invSA[i], pk.invSC[i]
			local a = sRel * invSA
			local b = u * invSC
			local baseEnv = exp(-(a * a + b * b))
			local md, mr, mp = pk.md[i] or 0, pk.mr[i] or 0, pk.mp[i] or 0
			local mod, dModDs = 1.0, 0.0
			if md ~= 0 and mr ~= 0 then
				local arg = mr * sRel + mp
				mod = 1.0 + md * sin(arg)
				dModDs = md * mr * cos(arg)
			end
			local e = baseEnv * mod
			local kx_i, kz_i = pk.kdx[i], pk.kdz[i]
			local pkPhase = pk.phase[i] - pk.omegaScaled[i] * time + kx_i * ox + kz_i * oz
			local th = kx_i * lx + kz_i * lz + pkPhase
			local cs, sn = cos(th), sin(th)
			local hx, hz, ampPk = pk.hdx[i], pk.hdz[i], pk.amp[i]
			local da_dx, da_dz = dirX * invSA, dirZ * invSA
			local db_dx, db_dz = -dirZ * invSC, dirX * invSC
			local dBase_dx = -2 * baseEnv * (a * da_dx + b * db_dx)
			local dBase_dz = -2 * baseEnv * (a * da_dz + b * db_dz)
			local de_dx = dBase_dx * mod + baseEnv * dModDs * dirX
			local de_dz = dBase_dz * mod + baseEnv * dModDs * dirZ
			dispX += hx * e * cs
			dispZ += hz * e * cs
			y += ampPk * e * sn
			local dcos_dx, dcos_dz = -sn * kx_i, -sn * kz_i
			local dsin_dx, dsin_dz = cs * kx_i, cs * kz_i
			dXdx += hx * (de_dx * cs + e * dcos_dx)
			dXdz += hx * (de_dz * cs + e * dcos_dz)
			dZdx += hz * (de_dx * cs + e * dcos_dx)
			dZdz += hz * (de_dz * cs + e * dcos_dz)
			yx += ampPk * (de_dx * sn + e * dsin_dx)
			yz += ampPk * (de_dz * sn + e * dsin_dz)
		end

		local pe = sqrt((lx + dispX - (lx + refDispX)) ^ 2 + (y - refY) ^ 2 + (lz + dispZ - (lz + refDispZ)) ^ 2)
		if pe > maxPosErr then maxPosErr = pe end
		local rnx, rny, rnz, refJ = OceanRenderer.computeVertexFrame(refDXdx, refYx, refDZdx, refDXdz, refYz, refDZdz)
		local nx, ny, nz, jac = OceanRenderer.computeVertexFrame(dXdx, yx, dZdx, dXdz, yz, dZdz)
		local nErr = sqrt((nx - rnx) ^ 2 + (ny - rny) ^ 2 + (nz - rnz) ^ 2)
		if nErr > maxNormalErr then maxNormalErr = nErr end
		local jErr = abs(jac - refJ)
		if jErr > maxJErr then maxJErr = jErr end
		local fastFoam = 0.0
		if jac < srcThreshold then
			local ft = (srcThreshold - jac) / srcFalloff
			if ft > 1 then ft = 1 end
			fastFoam = ft * ft * (3 - 2 * ft)
		end
		local refFoam = 0.0
		if refJ < srcThreshold then
			local ft = (srcThreshold - refJ) / srcFalloff
			if ft > 1 then ft = 1 end
			refFoam = ft * ft * (3 - 2 * ft)
		end
		local foamErr = abs(fastFoam - refFoam)
		if foamErr > maxFoamErr then maxFoamErr = foamErr end
	end
	return {
		ok = checked > 0 and maxPosErr < 1e-3 and maxNormalErr < 1e-3 and maxJErr < 1e-4 and maxFoamErr < 1e-3,
		maxPosErr = maxPosErr,
		maxNormalErr = maxNormalErr,
		maxJErr = maxJErr,
		maxFoamErr = maxFoamErr,
		heightOnly = false,
		samples = checked,
		waveCount = m + pk.count,
		referenceComponents = rcount + rpk.count,
		filtered = lod.visualFilterCfg ~= nil and lod.visualFilterCfg.useGeometryWeight ~= false,
	}
end

function OceanRenderer:getStats()
	local near = self.LODs[1]
	local foamN = if near ~= nil then near.vertCount else 0
	local ws = if near ~= nil then near.waves else nil
	local cc = if ws ~= nil then ws.classCounts else nil
	local ca = if ws ~= nil then ws.classAmplitudes else nil
	local snapshotTime = if near ~= nil then near.snapshotTime or 0 else 0
	local simulationSampleTime = if near ~= nil then near.simulationSampleTime or 0 else 0
	local snapshotLeadMs = (snapshotTime - simulationSampleTime) * 1000
	local geoChunkMs = if near ~= nil then near.geoChunkMs or 0 else 0
	local geoCommitMs = if near ~= nil then near.geoCommitMs or 0 else 0
	local geoFullMs = if near ~= nil then near.geoFullMs or 0 else 0
	local geoSnapshotMs = if near ~= nil then (near.geoSnapshotMs or geoFullMs) else 0
	local snapshotFrames = if near ~= nil then near.snapshotFrames or 1 else 1
	local snapshotHz = if near ~= nil then near.snapshotHz or 0 else 0
	local shadeHz = if near ~= nil then near.shadeHz or 0 else 0
	local uvHz = if near ~= nil then near.uvHz or 0 else 0
	local nearMs = if near ~= nil then (near.frameMs or near.lastFrameMs or 0) else 0
	local rings = self.RingDiagnostics or {}
	local ringSummaryParts = {}
	local effectiveWaves = 0
	local filterMinWavelength = 0
	local ringVisibility = ""
	local ringCadenceHz = 0
	for i = 1, #rings do
		local r = rings[i]
		ringSummaryParts[i] = string.format(
			"%s:vis=%s,comp=%d/%d,lam=%.0f,cad=%.0f/%.0f,spacing=%.2f",
			tostring(r.name),
			tostring(r.visible == true),
			tonumber(r.effectiveComponents) or 0,
			tonumber(r.totalComponents) or 0,
			tonumber(r.filterMinWavelength) or 0,
			tonumber(r.cadenceHz) or 0,
			tonumber(r.diagnosticCadenceHz) or 0,
			tonumber(r.spacing) or 0
		)
		if r.visible == true then
			effectiveWaves = tonumber(r.effectiveComponents) or 0
			filterMinWavelength = tonumber(r.filterMinWavelength) or 0
			ringVisibility = if ringVisibility == "" then tostring(r.name) else (ringVisibility .. "," .. tostring(r.name))
			ringCadenceHz = tonumber(r.cadenceHz) or 0
		end
	end
	local identity = self.WaveIdentity or {}
	local debugHash = if ws ~= nil and type(ws.debugHashString) == "string" then ws.debugHashString else ""
	return {
		updateMs = self.SmoothedUpdateMs,
		lastMs = self.LastUpdateMs,
		fps = self.SmoothedFps,
		totalVertices = self.TotalVertices,
		totalTriangles = self.TotalTriangles,
		nearVerts = if near ~= nil then near.vertCount else 0,
		nearTris = if near ~= nil then near.triCount else 0,
		gridCells = if near ~= nil then near.cells else 0,
		gridCellSizeNominal = if near ~= nil then near.gridCellSizeNominal or near.cellSize or 0 else 0,
		gridCenterSpacing = if near ~= nil then near.gridCenterSpacing or 0 else 0,
		nearMs = nearMs,
		geoMs = if near ~= nil then near.geoMs or 0 else 0,
		geoChunkMs = geoChunkMs,
		geoCommitMs = geoCommitMs,
		geoSnapshotMs = geoSnapshotMs,
		shadeMs = if near ~= nil then near.shadeMs or 0 else 0,
		shadeHz = shadeHz,
		uvHz = uvHz,
		geoLoopMs = if near ~= nil then near.geoMs or 0 else 0,
		-- Legacy QA aliases now backed by real measured phase costs (no fake zeros).
		geoSlowMs = geoChunkMs,
		geoBatchMs = geoCommitMs,
		geoSlowCount = snapshotFrames,
		shadeStride = if near ~= nil and #near.shadeSlices > 0 then math.max(#near.shadeSlices / math.max(near.shadeSlicesPerFrame or 1, 1), 1) else 0,
		waveCount = if near ~= nil then near.waveCount + near.pk.count else 0,
		baseWaves = if near ~= nil then near.waveCount else 0,
		packetWaves = if near ~= nil then near.pk.count else 0,
		smallWaves = if cc ~= nil then cc.small or 0 else 0,
		mediumWaves = if cc ~= nil then cc.medium or 0 else 0,
		bigWaves = if cc ~= nil then cc.big or 0 else 0,
		hugeWaves = if cc ~= nil then cc.huge or 0 else 0,
		waveClasses = if cc ~= nil then string.format("small=%d,medium=%d,big=%d,huge=%d", cc.small or 0, cc.medium or 0, cc.big or 0, cc.huge or 0) else "",
		hugeAmplitude = if ca ~= nil then ca.huge or 0 else 0,
		hs = if near ~= nil then near.spectrumHs else 0,
		baseHs = if ws ~= nil then ws.baseHs or 0 else 0,
		steepnessSum = if ws ~= nil then ws.steepnessSum or 0 else 0,
		totalAmp = if near ~= nil then near.totalAmp else 0,
		foamAvg = if near ~= nil and foamN > 0 then (near.foamSum or 0) / foamN else 0,
		uvMs = if near ~= nil then near.uvMs or 0 else 0,
		geoFullMs = geoFullMs,
		shadeSliceMs = if near ~= nil then near.shadeSliceMs or 0 else 0,
		snapshotFrames = snapshotFrames,
		snapshotHz = snapshotHz,
		snapshotTime = snapshotTime,
		snapshotStartTime = if near ~= nil then near.snapshotStartTime or 0 else 0,
		snapshotCommitTime = if near ~= nil then near.snapshotCommitTime or 0 else 0,
		simulationSampleTime = simulationSampleTime,
		snapshotLeadMs = snapshotLeadMs,
		oceanHoleFaces = if near ~= nil then near.holeFaceCount or 0 else 0,
		oceanFaceCount = if near ~= nil then (near.faceCount or near.triCount or 0) else 0,
		cavePoolFound = self.CavePoolFound == true,
		caveMaskVersion = self.CaveMaskVersion or 0,
		seaState = if ws ~= nil then ws.seaStateName or "VeryRough" else "VeryRough",
		seaStateTarget = if ws ~= nil then ws.seaStateTarget or "VeryRough" else "VeryRough",
		seaStateTransitioning = ws ~= nil and ws.seaStateTransitioning == true,
		foamMultiplier = if ws ~= nil then ws.foamMultiplier or 1 else 1,
		breakThreshold = if ws ~= nil then ws.breakThreshold or 0.74 else 0.74,
		foamJThreshold = if ws ~= nil then ws.foamThreshold or 0.64 else 0.64,
		steepnessBudget = if ws ~= nil then ws.stateSteepnessBudget or 0 else 0,
		rareActive = ws ~= nil and ws.rareActive == true,
		rareStrength = if ws ~= nil then ws.rareStrength or 0 else 0,
		activeStageProfile = self.ActiveStageProfile or DEFAULT_STAGE,
		activeLookId = self.ActiveLookId or DEFAULT_LOOK_ID,
		stageBlend = self.StageBlend or 1,
		specCap = self.SpecCap or 0.18,
		-- Visual ring / visual-sampler diagnostics (near/mid/far policy).
		oceanRingCount = #self.LODs,
		oceanRingPlanCount = #rings,
		oceanEffectiveWaves = effectiveWaves,
		oceanFilterMinWavelength = filterMinWavelength,
		oceanRingVisibility = ringVisibility,
		oceanRingCadenceHz = ringCadenceHz,
		oceanRingSummary = table.concat(ringSummaryParts, "|"),
		ringDiagnostics = rings,
		-- Canonical wave identity + bank/state debug hash.
		oceanWaveSeed = identity.Seed,
		oceanWaveEpoch = identity.Epoch,
		oceanWavePreset = identity.Preset or self.PresetName,
		oceanWavePresetRevision = identity.PresetRevision,
		oceanWaveConfigVersion = identity.ConfigVersion,
		oceanWaveIdentityHash = identity.IdentityHash or "",
		oceanWaveDebugHash = debugHash,
		oceanLightningPulse = self._lightningPulse or 0,
	}
end

return OceanRenderer
