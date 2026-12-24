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
  OceanFaceCount, CavePoolFound, CaveMaskVersion).
- The shared StormWaveSet provides a multi-scale small/medium/big/huge
  spectrum + localized huge packet. Visual geometry evaluates the full
  spectrum; shallow-band vertices use OceanWaves.sampleInto for exact
  shoaling/dispersion.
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
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local OceanRenderer = {}
OceanRenderer.__index = OceanRenderer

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
}

OceanRenderer.TargetUvHz = TARGET_UV_HZ
OceanRenderer.TargetShadeHz = TARGET_SHADE_HZ
OceanRenderer.CadenceMaxCatchUp = CADENCE_MAX_CATCH_UP
OceanRenderer.CAVE_POOL_MARGIN = CAVE_POOL_MARGIN

local function finiteNumber(value, fallback)
	if type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge then
		return value
	end
	return fallback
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

local function buildFoamLUT(palette, steps)
	local shadow = palette.FoamShadow or palette.MintPale or palette.FoamWhite
	local body = palette.FoamBody or palette.FoamWhite
	local bright = palette.FoamBright or palette.FoamWhite
	local lut = table.create(steps)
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
	return lut
end

local function sliceArray(src, a, b)
	local out = table.create(b - a + 1)
	for i = a, b do
		out[i - a + 1] = src[i]
	end
	return out
end

local function prepareWaveArrays(OceanWaves, lod, waveSet, filterWavelength)
	local list = OceanWaves.listWaves(waveSet)
	local kdx, kdz, amp, hdx, hdz = {}, {}, {}, {}, {}
	local omegaScaled, phase = {}, {}
	local count = 0
	local totalA = 0
	local packetTotalA = 0
	local cfg = waveSet.config
	local timeScale = cfg.timeScale
	local waveFilter = if filterWavelength ~= nil then filterWavelength else (cfg.FilterWavelength or 0)

	local pk = {
		count = 0,
		dx = {}, dz = {}, tough = {},
		amp = {}, steep = {}, hdx = {}, hdz = {},
		kdx = {}, kdz = {}, omegaScaled = {}, phase = {},
		s0 = {}, u0 = {}, cg = {}, invSA = {}, invSC = {},
		wrap = {}, tRefScaled = {}, constS = {}, constU = {},
	}

	for i = 1, #list do
		local w = list[i]
		local use = w.amplitude > 1.0e-6 and w.steepness > 0
		if waveFilter > 0 then
			use = use and w.wavelength >= waveFilter
		end
		if use then
			local k = w.wavenumber
			local dx, dz = w.directionX, w.directionZ
			local a, st = w.amplitude, w.steepness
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
				pk.phase[n] = w.phase
				pk.s0[n], pk.u0[n] = p.s0, p.u0
				pk.cg[n] = p.groupSpeed
				pk.invSA[n] = 1.0 / math.max(p.sigmaAlong, 1.0)
				pk.invSC[n] = 1.0 / math.max(p.sigmaCross, 1.0)
				pk.wrap[n] = math.max(p.wrapLength, 1.0)
				pk.tRefScaled[n] = (p.referenceTime or 0.0) * timeScale
				pk.constS[n], pk.constU[n] = 0.0, 0.0
				packetTotalA += abs(a)
			else
				count += 1
				kdx[count] = k * dx
				kdz[count] = k * dz
				amp[count] = a
				hdx[count] = horiz * dx
				hdz[count] = horiz * dz
				omegaScaled[count] = w.angularFrequency * timeScale
				phase[count] = w.phase
				totalA += abs(a)
			end
		end
	end

	lod.waves = waveSet
	lod.waveCount = count
	lod.pk = pk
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
	self.CausticCfg = config.CausticOverlay or {}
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
	local aTex = math.rad(-14.04)
	local uvRot = aTex - wa
	self.UVRC, self.UVRS = math.cos(uvRot), math.sin(uvRot)
	self.WindX, self.WindZ = math.cos(wa), math.sin(wa)
	local wa2, wa3 = wa + 0.62, wa - 0.55
	self.ChopX2, self.ChopZ2 = math.cos(wa2), math.sin(wa2)
	self.ChopX3, self.ChopZ3 = math.cos(wa3), math.sin(wa3)
	return self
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
	local old = self.Region
	local changed = old == nil
		or old.FromPart ~= fromPart
		or old.Transition ~= transition
		or old.CaveWaterY ~= caveY
		or (old.Position - pos).Magnitude > 1.0e-4
		or (old.Look - look).Magnitude > 1.0e-5
	if changed then
		self.Region = {
			Position = pos,
			Look = look,
			Transition = transition,
			CaveWaterY = caveY,
			FromPart = fromPart,
		}
	end
	return changed
end

-- Pure region alpha at world XZ; uses the shared WaterSurfaceSampler formula.
function OceanRenderer:_regionBlendAt(wx, wz)
	local r = self.Region
	local sampler = self.WaterSurfaceSampler
	if sampler ~= nil and type(sampler.computeRegionBlend) == "function" then
		return sampler.computeRegionBlend(Vector3.new(wx, 0, wz), r.Position, r.Look, r.Transition)
	end
	local dx = wx - r.Position.X
	local dy = 0 - r.Position.Y
	local dz = wz - r.Position.Z
	local distance = dx * r.Look.X + dy * r.Look.Y + dz * r.Look.Z
	return smooth01(distance / math.max(r.Transition, 1.0e-4))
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
		prepareWaveArrays(self.OceanWaves, lod, ws, lod.spec.filterWavelength)
		lod.sourceFoamThreshold = ws.config.foamThreshold or 0.64
		lod.sourceFoamFalloff = math.max(ws.config.foamFalloff or 0.28, 1.0e-4)
		lod.spectrumHs = ws.spectrumHs or 0
		self.StateFoam = ws.foamMultiplier or 1.0
		self.StateBreakThreshold = ws.breakThreshold or 0.74
		self.StateSteepness = ws.steepnessSum or 0
		self._stateDirty = true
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

	local waves = self.StormWaveSet.create(OceanWaves, Config, self.PresetName)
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
	prepareWaveArrays(OceanWaves, lod, waves, spec.filterWavelength)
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
	if spec.name == "OceanNear" and self.OverlayTemplate ~= nil and self.CausticCfg.Enabled ~= false then
		local appearance = self.OverlayTemplate:Clone()
		appearance.Name = "OceanCausticOverlay"
		self:_applyAppearanceTextures(appearance)
		appearance.Parent = meshPart
		lod.overlay = appearance
	end
	meshPart.CFrame = CFrame.new(originX, spec.lift, originZ)
	meshPart.Parent = folder
	lod.meshPart = meshPart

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
	local fresnelColor = self.Config.Palette.Fresnel
	local specularColor = self.Config.Palette.Specular
	local specPower = self.SpecPower
	local specStrength = self.SpecStrength
	local specThreshold = math.clamp(self.SpecThreshold, 0.01, 0.99)
	local specDenom = 1.0 / math.max(1e-4, 1.0 - specThreshold)
	local wDX, wDZ = self.WindX, self.WindZ
	local c2x, c2z = self.ChopX2, self.ChopZ2
	local c3x, c3z = self.ChopX3, self.ChopZ3
	local animT = time - self.DisplayEpoch
	local debugFoam = self.DebugFoam

	local flash = 0
	local rawBolt = Workspace:GetAttribute("StormLightningFlash")
	local rawSheet = Workspace:GetAttribute("StormSheetFlash")
	local rawBeam = Workspace:GetAttribute("StormLightningBoltFlash")
	if type(rawBolt) == "number" then flash += rawBolt end
	if type(rawSheet) == "number" then flash += rawSheet * 0.55 end
	if type(rawBeam) == "number" then flash += rawBeam * 0.35 end
	flash = math.clamp(flash, 0, 1.25)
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
			local fres = ((1 - ndv) ^ 3) * fresnelStrength * (0.45 + 0.55 * hn)
			if fres > 0.002 then
				color = color:Lerp(fresnelColor, clamp01(fres))
			end

			-- Restrained Blinn-style wet highlight driven by config SpecPower/
			-- SpecStrength/SpecThreshold. DebugSpecular=false isolates it for A/B.
			local hx, hy, hz = vx + kx, vy + ky, vz + kz
			local hLen = sqrt(hx * hx + hy * hy + hz * hz)
			if self.DebugSpecular ~= false and hLen > 1e-4 then
				hx, hy, hz = hx / hLen, hy / hLen, hz / hLen
				local ndh = nux * hx + nuy * hy + nuz * hz
				if ndh > specThreshold then
					local spec = math.max(0, (ndh - specThreshold) * specDenom)
					spec = (spec ^ specPower) * specStrength
					if spec > 0.001 then
						color = color:Lerp(specularColor, math.min(spec, 0.18))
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
		if flash > 0.02 then
			local fl = flash * (0.26 + 0.16 * hn)
			if fl > 0.6 then fl = 0.6 end
			color = color:Lerp(flashColor, fl)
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
	if self.SeaStateController ~= nil and type(self.SeaStateController.update) == "function" then
		pcall(self.SeaStateController.update, time)
	end
	for i = 1, #self.LODs do
		local lod = self.LODs[i]
		lod.simulationSampleTime = time
		self:_syncSeaState(lod, time, false)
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
	local flashNow = (type(rawBolt) == "number" and rawBolt or 0) + (type(rawSheet) == "number" and rawSheet or 0) * 0.55
	local flashing = flashNow > 0.02 or self._lastFlash > 0.02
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
	local specs = if self.Mobile then self.Config.MobileLODs else self.Config.LODs
	for i = 1, #specs do
		self.LODs[i] = self:_buildLOD(specs[i], folder)
	end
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

function OceanRenderer:setPreset(presetName)
	presetName = presetName or "stormy"
	if self.PresetName == presetName then
		return false
	end
	self.PresetName = presetName
	local presetCfg = self.Config.PresetOverrides and self.Config.PresetOverrides[presetName]
	self.PresetMaxFoam = (presetCfg and presetCfg.maxFoamOpacity) or self.Config.MaxFoamOpacity
	self.MaxFoamOpacity = self.PresetMaxFoam
	if not self.Running then
		return true
	end
	local OceanWaves = self.OceanWaves
	local waves = self.StormWaveSet.create(OceanWaves, self.Config, presetName)
	local cam = Workspace.CurrentCamera
	local camPos = if cam ~= nil then cam.CFrame.Position else Vector3.zero
	local now = Workspace:GetServerTimeNow()
	for i = 1, #self.LODs do
		local lod = self.LODs[i]
		prepareWaveArrays(OceanWaves, lod, waves, lod.spec.filterWavelength)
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
	self:_publishWaveStats()
	return true
end

function OceanRenderer:verifySampler(samples)
	samples = samples or 48
	local lod = self.LODs[1]
	if lod == nil then
		return { ok = false }
	end
	local OceanWaves = self.OceanWaves
	local scratch = OceanWaves.newSampleTable()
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
		OceanWaves.sampleInto(scratch, lod.waves, wx, wz, time)
		local refX, refY, refZ = scratch.x - ox, scratch.y, scratch.z - oz
		local refNormal = scratch.normal
		local refJ = scratch.jacobian or 1
		local refFoam = scratch.foamSource or 0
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
			local e = exp(-(a * a + b * b))
			local kx_i, kz_i = pk.kdx[i], pk.kdz[i]
			local pkPhase = pk.phase[i] - pk.omegaScaled[i] * time + kx_i * ox + kz_i * oz
			local th = kx_i * lx + kz_i * lz + pkPhase
			local cs, sn = cos(th), sin(th)
			local hx, hz, ampPk = pk.hdx[i], pk.hdz[i], pk.amp[i]
			local da_dx, da_dz = dirX * invSA, dirZ * invSA
			local db_dx, db_dz = -dirZ * invSC, dirX * invSC
			local de_dx = -2 * e * (a * da_dx + b * db_dx)
			local de_dz = -2 * e * (a * da_dz + b * db_dz)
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
		local pe = sqrt((lx + dispX - refX) ^ 2 + (y - refY) ^ 2 + (lz + dispZ - refZ) ^ 2)
		if pe > maxPosErr then maxPosErr = pe end
		local nx, ny, nz, jac = OceanRenderer.computeVertexFrame(dXdx, yx, dZdx, dXdz, yz, dZdz)
		local nErr = sqrt((nx - refNormal.X) ^ 2 + (ny - refNormal.Y) ^ 2 + (nz - refNormal.Z) ^ 2)
		if nErr > maxNormalErr then maxNormalErr = nErr end
		local jErr = abs(jac - refJ)
		if jErr > maxJErr then maxJErr = jErr end
		local fastFoam = 0.0
		if jac < srcThreshold then
			local ft = (srcThreshold - jac) / srcFalloff
			if ft > 1 then ft = 1 end
			fastFoam = ft * ft * (3 - 2 * ft)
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
	}
end

return OceanRenderer
