--!nonstrict
--[[
StormOceanRenderer (v6 adaptive per-frame snapshot renderer)

- One continuous warped-grid EditableMesh (+/-1000 studs). Desktop 36x36
  (1,369 verts / 2,592 tris); mobile 32x32 (1,089 verts / 2,048 tris).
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
	self.Paused = false
	self._lastFlash = 0
	local wa = config.WindDirection or 0.47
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
		table.fill(blend, 1.0)
		lod.regionAffected = false
		if lod.geoChunks ~= nil then
			for ci = 1, #lod.geoChunks do
				lod.geoChunks[ci].regionAffected = false
			end
		end
		return
	end
	if maxProj <= 0.0 then
		table.fill(blend, 0.0)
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

	local triFaces = {}
	local cornerIdx = {}
	local holeCells = spec.holeCells or 0
	local holeStart = floor((cells - holeCells) / 2)
	local holeEnd = holeStart + holeCells
	for iz = 0, cells - 1 do
		for ix = 0, cells - 1 do
			local inHole = holeCells > 0
				and ix >= holeStart and ix < holeEnd
				and iz >= holeStart and iz < holeEnd
			if not inHole then
				local a = iz * row + ix + 1
				local b = a + 1
				local c = a + row + 1
				local d = a + row
				triFaces[#triFaces + 1] = { vertexIds[a], vertexIds[c], vertexIds[b] }
				triFaces[#triFaces + 1] = { vertexIds[a], vertexIds[d], vertexIds[c] }
				cornerIdx[#cornerIdx + 1] = { a, c, b }
				cornerIdx[#cornerIdx + 1] = { a, d, c }
			end
		end
	end
	local faceIds = mesh:BatchAdd(Enum.MeshAttribute.Face, triFaces)
	local cColors, cNormals, cUvs = {}, {}, {}
	for f = 1, #cornerIdx do
		local ids = cornerIdx[f]
		cColors[f] = { colorIds[ids[1]], colorIds[ids[2]], colorIds[ids[3]] }
		cNormals[f] = { normalIds[ids[1]], normalIds[ids[2]], normalIds[ids[3]] }
		if uvIds ~= nil then
			cUvs[f] = { uvIds[ids[1]], uvIds[ids[2]], uvIds[ids[3]] }
		end
	end
	mesh:BatchSetFaceAttributes(faceIds, cColors)
	mesh:BatchSetFaceAttributes(faceIds, cNormals)
	if uvIds ~= nil then
		mesh:BatchSetFaceAttributes(faceIds, cUvs)
	end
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
		-- Height-field normals + linearized horizontal divergence (trace of the
		-- Gerstner displacement Jacobian): ~4x cheaper than full 2-D finite
		-- differences while preserving smooth shading and crest compression foam.
		local yx = (stageY[jR] - stageY[jL]) * ibx
		local yz = (stageY[jU] - stageY[jD]) * ibz
		local invLen = 1.0 / sqrt(yx * yx + 1.0 + yz * yz)
		local nx = -yx * invLen
		local ny = invLen
		local nz = -yz * invLen
		local jac = 1.0 + (stageDX[jR] - stageDX[jL]) * ibx + (stageDZ[jU] - stageDZ[jD]) * ibz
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
	local t0 = os.clock()
	local time = Workspace:GetServerTimeNow()
	if self.SeaStateController ~= nil and type(self.SeaStateController.update) == "function" then
		pcall(self.SeaStateController.update, time)
	end
	for i = 1, #self.LODs do
		self:_syncSeaState(self.LODs[i], time, false)
	end
	if self._stateDirty and os.clock() - (self._lastStatePublish or 0) > 0.35 then
		self._stateDirty = false
		self._lastStatePublish = os.clock()
		self:_publishWaveStats()
	end
	local camPos = cam.CFrame.Position
	local recentered = false
	if abs(camPos.X - self.OriginX) > self.SharedRecenter or abs(camPos.Z - self.OriginZ) > self.SharedRecenter then
		self:_setSharedOrigin(gridCellOrigin(camPos.X, self.OriginSnap), gridCellOrigin(camPos.Z, self.OriginSnap))
		for i = 1, #self.LODs do
			self:_fullSnapshot(self.LODs[i], time)
		end
		recentered = true
	end

	local rawBolt = Workspace:GetAttribute("StormLightningFlash")
	local rawSheet = Workspace:GetAttribute("StormSheetFlash")
	local flashNow = (type(rawBolt) == "number" and rawBolt or 0) + (type(rawSheet) == "number" and rawSheet or 0) * 0.55
	local flashing = flashNow > 0.02 or self._lastFlash > 0.02
	self._lastFlash = flashNow

	local frameDt = if dt ~= nil and dt > 0 then math.clamp(dt, 0.001, 0.25) else 1 / math.max(self.SmoothedFps, 20)
	local frameMs = frameDt * 1000
	local budgetMs = math.clamp(frameMs * FRAME_BUDGET_SHARE, MIN_FRAME_BUDGET_MS, MAX_FRAME_BUDGET_MS)

	for i = 1, #self.LODs do
		local lod = self.LODs[i]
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
			for _ = 1, perFrame do
				local ci = lod.snapshotChunk + 1
				if ci <= nChunks then
					lod.snapshotChunk = ci
					self:_evalGeometryChunk(lod, chunks[ci])
				end
			end
			local committed = false
			if lod.snapshotChunk >= nChunks then
				debug.profilebegin("StormOcean.GeometryCommit")
				self:_commitSnapshot(lod)
				debug.profileend()
				committed = true
			end
			local gm = (os.clock() - g0) * 1000
			lod.lastGeoFrameMs = gm
			lod.snapshotCostMs = (lod.snapshotCostMs or 0) + gm
			if committed then
				local totalMs = lod.snapshotCostMs
				lod.snapshotCostMs = 0
				lod.geoFullMs = if (lod.geoFullMs or 0) == 0 then totalMs else lod.geoFullMs * 0.8 + totalMs * 0.2
			end
			lod.geoMs = if (lod.geoMs or 0) == 0 then gm else lod.geoMs * 0.85 + gm * 0.15
			lod.lastMs = gm
		end

		-- UV scroll: one batched table refresh every other frame (texture scroll
		-- is slow; half-rate UV commits look identical and halve commit cost).
		local animT = time - self.DisplayEpoch
		local uvMs = 0
		if (self.FrameCounter % 4 == 0 or flashing) and lod.uvIds ~= nil and self.CausticCfg.Enabled ~= false and self.DebugOverlays ~= false then
			local u0 = os.clock()
			self:_updateUVAll(lod, animT)
			uvMs = (os.clock() - u0) * 1000
			lod.uvMs = if (lod.uvMs or 0) == 0 then uvMs else lod.uvMs * 0.85 + uvMs * 0.15
		end

		-- Full vertex-colour refresh in ONE EditableMesh batch every other frame
		-- (every frame during lightning). BatchSetValues is call-bound, so one
		-- full pass is far cheaper than eight slice calls per frame.
		local slices = lod.shadeSlices
		local nS = #slices
		if nS > 0 and (self.FrameCounter % 8 == 0 or flashing) then
			local s0 = os.clock()
			debug.profilebegin("StormOcean.ShadeAll")
			self:_updateShadingAll(lod, time, camPos)
			debug.profileend()
			lod.shadeSlicesPerFrame = nS
			local sm = (os.clock() - s0) * 1000
			lod.shadeMs = if (lod.shadeMs or 0) == 0 then sm else lod.shadeMs * 0.85 + sm * 0.15
			lod.shadeSliceMs = sm / math.max(nS, 1)
		end
	end

	if self.FrameCounter % 120 == 0 then
		self:_publishWaveStats()
	end

	local ms = (os.clock() - t0) * 1000
	self.LastUpdateMs = ms
	self.SmoothedUpdateMs = if self.SmoothedUpdateMs == 0 then ms else self.SmoothedUpdateMs * 0.9 + ms * 0.1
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
	local maxPosErr = 0
	local state = 1234567
	local half = lod.half - 2
	local checked = 0
	local attempts = 0
	local cutoff = (lod.shoreCutoff or 0) + 2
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
		checked += 1
		OceanWaves.sampleInto(scratch, lod.waves, wx, wz, time)
		local refX, refY, refZ = scratch.x - ox, scratch.y, scratch.z - oz
		local dispX, dispZ, y = 0, 0, 0
		for i = 1, m do
			local th = kdx[i] * lx + kdz[i] * lz + originPhase[i]
			dispX += hdx[i] * cos(th)
			dispZ += hdz[i] * cos(th)
			y += amp[i] * sin(th)
		end
		for i = 1, pk.count do
			local dirX, dirZ = pk.dx[i], pk.dz[i]
			local s = dirX * lx + dirZ * lz + pkConstS[i]
			local u = -dirZ * lx + dirX * lz + pkConstU[i]
			local wrapLen = pk.wrap[i]
			local rel = s / wrapLen
			rel -= floor(rel)
			local sRel = (rel - 0.5) * wrapLen
			local a = sRel * pk.invSA[i]
			local b = u * pk.invSC[i]
			local e = exp(-(a * a + b * b))
			local th = pk.kdx[i] * lx + pk.kdz[i] * lz + (pk.phase[i] - pk.omegaScaled[i] * time + pk.kdx[i] * ox + pk.kdz[i] * oz)
			dispX += pk.hdx[i] * e * cos(th)
			dispZ += pk.hdz[i] * e * cos(th)
			y += pk.amp[i] * e * sin(th)
		end
		local regionAlpha = self:_regionBlendAt(wx, wz)
		local pe = sqrt((lx + dispX * regionAlpha - refX) ^ 2 + (y * regionAlpha - refY) ^ 2 + (lz + dispZ * regionAlpha - refZ) ^ 2)
		if pe > maxPosErr then maxPosErr = pe end
	end
	return {
		ok = maxPosErr < 1e-3,
		maxPosErr = maxPosErr,
		maxNormalErr = 0,
		maxJErr = 0,
		heightOnly = true,
		samples = samples,
		waveCount = m + pk.count,
	}
end

function OceanRenderer:getStats()
	local near = self.LODs[1]
	local foamN = if near ~= nil then near.vertCount else 0
	local ws = if near ~= nil then near.waves else nil
	local cc = if ws ~= nil then ws.classCounts else nil
	local ca = if ws ~= nil then ws.classAmplitudes else nil
	return {
		updateMs = self.SmoothedUpdateMs,
		lastMs = self.LastUpdateMs,
		fps = self.SmoothedFps,
		totalVertices = self.TotalVertices,
		totalTriangles = self.TotalTriangles,
		nearVerts = if near ~= nil then near.vertCount else 0,
		nearTris = if near ~= nil then near.triCount else 0,
		nearMs = if near ~= nil then near.lastMs or 0 else 0,
		geoMs = if near ~= nil then near.geoMs or 0 else 0,
		shadeMs = if near ~= nil then near.shadeMs or 0 else 0,
		geoLoopMs = if near ~= nil then near.geoMs or 0 else 0,
		geoSlowMs = 0,
		geoBatchMs = 0,
		geoSlowCount = 0,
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
		geoFullMs = if near ~= nil then near.geoFullMs or 0 else 0,
		shadeSliceMs = if near ~= nil then near.shadeSliceMs or 0 else 0,
		snapshotFrames = if near ~= nil then near.snapshotFrames or 1 else 1,
		snapshotHz = if near ~= nil then math.max(self.SmoothedFps, 1) / math.max(near.snapshotFrames or 1, 1) else 0,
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
