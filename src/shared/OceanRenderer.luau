--!nonstrict
--[[
OceanRenderer - optimized client-side stylized Gerstner ocean (EditableMesh).

Optimization notes (measured in Studio):
- The original implementation sampled all 14,035 vertices every frame through
  OceanWaves.sampleInto (~200 ms/frame). The detailed ocean is now a 300x300
  stud sheet (41x41 vertices, 3,200 triangles) plus cheap horizon rings, and
  the hot loop is a specialized deep-water Gerstner evaluator that computes
  only what rendering needs (displacement, analytic normal, Jacobian). It is
  verified against OceanWaves.sampleSurface.
- Colours use a precomputed 256-entry ramp LUT; noise values are precomputed
  per vertex (never math.noise in the hot loop).
- Mid/Far rings update every 4/8 frames; the Near sheet every frame.
- Total: 5,072 triangles, 2,747 vertices, 6 waves. Detailed playable ocean is
  exactly 300 x 300 studs; Mid/Far rings extend the horizon cheaply.

All geometry is client-only; the server never creates ocean meshes.
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local AssetService = game:GetService("AssetService")

local OceanRenderer = {}
OceanRenderer.__index = OceanRenderer

local sin = math.sin
local cos = math.cos
local sqrt = math.sqrt
local abs = math.abs
local floor = math.floor
local exp = math.exp
local clamp = math.clamp

local function clamp01(x)
	if x < 0 then
		return 0
	elseif x > 1 then
		return 1
	end
	return x
end

local function smoothstep01(x)
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end

local function smoothstep(edge0, edge1, x)
	local t = clamp01((x - edge0) / (edge1 - edge0))
	return t * t * (3 - 2 * t)
end

local function buildRampLUT(config, steps)
	local lut = table.create(steps)
	local thresholds = config.RampThresholds
	local bands = config.RampBandColors
	local t1, t2, t3 = thresholds[1], thresholds[2], thresholds[3]
	local b0, b1, b2, b3 = bands[1], bands[2], bands[3], bands[4]
	for i = 1, steps do
		local t = (i - 1) / (steps - 1)
		local c
		if t < t1 then
			c = b0[1]:Lerp(b0[2], t / t1)
		elseif t < t2 then
			c = b1[1]:Lerp(b1[2], (t - t1) / (t2 - t1))
		elseif t < t3 then
			c = b2[1]:Lerp(b2[2], (t - t2) / (t3 - t2))
		else
			c = b3[1]:Lerp(b3[2], (t - t3) / (1 - t3))
		end
		lut[i] = c
	end
	return lut
end

local function buildFoamLUT(palette, steps)
	local lut = table.create(steps)
	local low = palette.MintPale:Lerp(palette.FoamWhite, 0.62)
	for i = 1, steps do
		local f = (i - 1) / (steps - 1)
		local c = low:Lerp(palette.FoamWhite, math.min(f * 1.8, 1))
		if f > 0.62 then
			c = c:Lerp(palette.FoamCore, (f - 0.62) / 0.38 * 0.75)
		end
		lut[i] = c
	end
	return lut
end

local function buildWaveSet(OceanWaves, config, presetDef)
	local overrides = {}
	local src = presetDef.waveOverrides or {}
	for k, v in pairs(src) do
		overrides[k] = v
	end
	overrides.seed = config.Seed
	overrides.windDirection = config.WindDirection
	overrides.windSpeed = config.WindSpeed
	overrides.waveCount = config.WaveCount
	overrides.seaDepth = config.SeaDepth
	overrides.depthFunction = config.DepthAt
	overrides.shoalTransition = config.ShoalTransition or 0.45
	return OceanWaves.createWaveSet(presetDef.wavePreset, overrides)
end

-- Pack the waves used by one LOD into flat numeric arrays for the hot loop.
local function prepareWaveArrays(OceanWaves, lod, waveSet, filterWavelength)
	local list = OceanWaves.listWaves(waveSet)
	local kdx = {}
	local kdz = {}
	local amp = {}
	local hdx = {}
	local hdz = {}
	local akdx = {}
	local akdz = {}
	local sdx2 = {}
	local sdz2 = {}
	local sdxdz = {}
	local omegaScaled = {}
	local phase = {}
	-- shallow-water fields
	local wK = {}
	local wDirX = {}
	local wDirZ = {}
	local wAmp = {}
	local wSteep = {}
	local wOmega = {}
	local wPhase = {}
	local count = 0
	local totalA = 0
	local minK = math.huge
	local cfg = waveSet.config
	local timeScale = cfg.timeScale
	for i = 1, #list do
		local w = list[i]
		local use = w.amplitude > 1.0e-6 and w.steepness > 0
		if filterWavelength ~= nil then
			use = use and w.wavelength >= filterWavelength
		end
		if use then
			count += 1
			local k = w.wavenumber
			local dx = w.directionX
			local dz = w.directionZ
			local a = w.amplitude
			local st = w.steepness
			local horiz = st / k
			kdx[count] = k * dx
			kdz[count] = k * dz
			amp[count] = a
			hdx[count] = horiz * dx
			hdz[count] = horiz * dz
			akdx[count] = a * k * dx
			akdz[count] = a * k * dz
			sdx2[count] = st * dx * dx
			sdz2[count] = st * dz * dz
			sdxdz[count] = st * dx * dz
			omegaScaled[count] = w.angularFrequency * timeScale
			phase[count] = w.phase
			wK[count] = k
			wDirX[count] = dx
			wDirZ[count] = dz
			wAmp[count] = a
			wSteep[count] = st
			wOmega[count] = w.angularFrequency
			wPhase[count] = w.phase
			if k < minK then
				minK = k
			end
			totalA += abs(a)
		end
	end
	lod.waves = waveSet
	lod.waveCount = count
	lod.kdx = kdx
	lod.kdz = kdz
	lod.amp = amp
	lod.hdx = hdx
	lod.hdz = hdz
	lod.akdx = akdx
	lod.akdz = akdz
	lod.sdx2 = sdx2
	lod.sdz2 = sdz2
	lod.sdxdz = sdxdz
	lod.omegaScaled = omegaScaled
	lod.phase = phase
	lod.wK = wK
	lod.wDirX = wDirX
	lod.wDirZ = wDirZ
	lod.wAmp = wAmp
	lod.wSteep = wSteep
	lod.wOmega = wOmega
	lod.wPhase = wPhase
	lod.originPhase = table.create(count, 0)
	lod.totalAmp = math.max(totalA, 0.001)
	lod.invHeightScale = 1 / (lod.totalAmp * 0.55)
	lod.timeScale = timeScale
	lod.sourceFoamThreshold = cfg.foamThreshold
	lod.sourceFoamFalloff = math.max(cfg.foamFalloff, 1.0e-4)
	lod.foamThreshold = cfg.foamThreshold
	lod.foamFalloff = math.max(cfg.foamFalloff, 1.0e-4)
	lod.foamStart = cfg.foamThreshold * 0.55
	lod.shoalTransition = cfg.shoalTransition or 2.0
	lod.maxShoalGain = cfg.maxShoalGain or 1.0
	lod.shoalSteepnessBoost = cfg.shoalSteepnessBoost or 0.0
	lod.maxSteepness = cfg.maxSteepness or 0.98
	lod.perWaveSteepnessCap = cfg.perWaveSteepnessCap or 0.25
	lod.baseSteepnessSum = waveSet.steepnessSum or 0
	lod.gravity = 35.0357
	lod.shallowCutoff = if count > 0 then lod.shoalTransition / minK else 0
	lod.dispCutoff = if count > 0 then 20.0 / minK else 0
end

local function gridCellOrigin(camValue, cellSize)
	return floor(camValue / cellSize + 0.5) * cellSize
end

function OceanRenderer.new(OceanWaves, OceanConfig, options)
	options = options or {}
	local self = setmetatable({}, OceanRenderer)
	self.OceanWaves = OceanWaves
	self.Config = OceanConfig
	self.PresetName = options.preset or "normal"
	self.PresetDef = OceanConfig.Presets[self.PresetName] or OceanConfig.Presets.normal
	self.Folder = nil
	self.LODs = {}
	self.Connections = {}
	self.Running = false
	self.FrameCounter = 0
	self.ShowDebug = options.showDebug == true
	self.Mobile = options.mobile == true
	self.LastUpdateMs = 0
	self.SmoothedUpdateMs = 0
	self.SmoothedFps = 60
	self.TotalVertices = 0
	self.TotalTriangles = 0
	self.RampLUT = buildRampLUT(OceanConfig, 256)
	self.FoamLUT = buildFoamLUT(OceanConfig.Palette, 16)
	self.TexturePeriod = options.texturePeriod or 300
	self.OverlayTemplate = options.overlayAppearanceTemplate
	self.DisplayEpoch = Workspace:GetServerTimeNow()
	self.DepthFunction = options.depthFunction or OceanConfig.DepthAt
	self.Config.DepthFunction = self.DepthFunction
	self.Seed = options.seed or OceanConfig.Seed
	self.Config.Seed = self.Seed
	self.OnAfterUpdate = options.onAfterUpdate
	self.FoamBoost = options.foamBoost or 1.0
	self.KeyX = OceanConfig.KeyLightDirection.X
	self.KeyY = OceanConfig.KeyLightDirection.Y
	self.KeyZ = OceanConfig.KeyLightDirection.Z
	self.MaxFoamOpacity = OceanConfig.MaxFoamOpacity or 0.96
	self.DebugCounters = {
		nearUpdates = 0,
		midUpdates = 0,
		farUpdates = 0,
		verticesProcessed = 0,
	}
	return self
end

function OceanRenderer:getWaveSet()
	if self.LODs[1] ~= nil then
		return self.LODs[1].waves
	end
	return nil
end

-- Precompute exact per-vertex per-wave coefficients (shoaling, tanh dispersion,
-- amplitude/steepness gains) from the shared depth field. This keeps the hot
-- render loop branch-free and numerically identical to OceanWaves.sampleSurface
-- at every depth while only doing tanh/sqrt work when the grid recenters.
function OceanRenderer:_buildVertexWaves(lod)
	local n = lod.vertCount
	local m = lod.waveCount
	if m <= 0 then
		lod.vAmp = {}
		lod.vHdx = {}
		lod.vHdz = {}
		lod.vAkdx = {}
		lod.vAkdz = {}
		lod.vSdx2 = {}
		lod.vSdz2 = {}
		lod.vSdxdz = {}
		lod.vPhase = {}
		lod.vOmegaScaled = {}
		lod.depth = table.create(n, 1000)
		return
	end
	local total = n * m
	if lod.vAmp == nil or #lod.vAmp ~= total then
		lod.vAmp = table.create(total, 0)
		lod.vHdx = table.create(total, 0)
		lod.vHdz = table.create(total, 0)
		lod.vAkdx = table.create(total, 0)
		lod.vAkdz = table.create(total, 0)
		lod.vSdx2 = table.create(total, 0)
		lod.vSdz2 = table.create(total, 0)
		lod.vSdxdz = table.create(total, 0)
		lod.vPhase = table.create(total, 0)
		lod.vOmegaScaled = table.create(total, 0)
		lod.depth = table.create(n, 1000)
	end
	local vAmp, vHdx, vHdz, vAkdx, vAkdz = lod.vAmp, lod.vHdx, lod.vHdz, lod.vAkdx, lod.vAkdz
	local vSdx2, vSdz2, vSdxdz = lod.vSdx2, lod.vSdz2, lod.vSdxdz
	local vPhase, vOmegaScaled, depthArr = lod.vPhase, lod.vOmegaScaled, lod.depth
	local wK, wDirX, wDirZ = lod.wK, lod.wDirX, lod.wDirZ
	local wAmp, wSteep, wOmega, wPhase = lod.wAmp, lod.wSteep, lod.wOmega, lod.wPhase
	local trans, maxGain, steepBoost = lod.shoalTransition, lod.maxShoalGain, lod.shoalSteepnessBoost
	local maxSteep, perCap, baseSteepSum, grav = lod.maxSteepness, lod.perWaveSteepnessCap, lod.baseSteepnessSum, lod.gravity
	local timeScale = lod.timeScale
	local depthFn = self.DepthFunction
	local ox, oz = lod.originX, lod.originZ
	local baseX, baseZ = lod.baseX, lod.baseZ
	local dispCut = lod.dispCutoff or 0
	if lod.usePerVertex == nil or #lod.usePerVertex ~= n then
		lod.usePerVertex = table.create(n, false)
	end
	local usePV = lod.usePerVertex

	for j = 1, n do
		local wx = ox + baseX[j]
		local wz = oz + baseZ[j]
		local depth = 1000.0
		if depthFn ~= nil then
			depth = depthFn(wx, wz)
		end
		depthArr[j] = depth
		local perVertex = depthFn ~= nil and dispCut > 0 and depth < dispCut
		usePV[j] = perVertex
		if not perVertex then
			-- Deep path used; skip expensive per-vertex coefficient storage.
			for i = 1, m do
				local idx = (j - 1) * m + i
				vAmp[idx] = 0
			end
		else
		local rawSteepSum, maxShoal, anyShoal = 0.0, 0.0, false
		for i = 1, m do
			local kd = wK[i] * depth
			if kd < trans then
				local shoal = smoothstep01(1.0 - kd / trans)
				local ampGain = 1.0 + (maxGain - 1.0) * shoal
				local steepGain = 1.0 + steepBoost * shoal
				rawSteepSum += wSteep[i] * ampGain * steepGain
				if shoal > maxShoal then
					maxShoal = shoal
				end
				anyShoal = true
			else
				rawSteepSum += wSteep[i]
			end
		end
		local steepScale = 1.0
		if anyShoal and rawSteepSum > 0.0 and maxShoal > 0.0 then
			local allowed = baseSteepSum + (maxSteep - baseSteepSum) * maxShoal
			if rawSteepSum > allowed then
				steepScale = allowed / rawSteepSum
			end
		end
		local base = (j - 1) * m
		for i = 1, m do
			local k = wK[i]
			local kd = k * depth
			local A = wAmp[i]
			local st = wSteep[i]
			if kd < trans then
				local shoal = smoothstep01(1.0 - kd / trans)
				local ampGain = 1.0 + (maxGain - 1.0) * shoal
				local steepGain = 1.0 + steepBoost * shoal
				A *= ampGain
				st = math.min(st * ampGain * steepGain * steepScale, perCap)
			elseif steepScale < 1.0 then
				st = math.min(st * steepScale, perCap)
			end
			local horiz = st / k
			local omega = if kd >= 20.0 then wOmega[i] else sqrt(grav * k * math.tanh(kd))
			local dxd, dzd = wDirX[i], wDirZ[i]
			local idx = base + i
			vAmp[idx] = A
			vHdx[idx] = horiz * dxd
			vHdz[idx] = horiz * dzd
			vAkdx[idx] = A * k * dxd
			vAkdz[idx] = A * k * dzd
			vSdx2[idx] = st * dxd * dxd
			vSdz2[idx] = st * dzd * dzd
			vSdxdz[idx] = st * dxd * dzd
			vPhase[idx] = k * (dxd * wx + dzd * wz) + wPhase[i]
			vOmegaScaled[idx] = omega * timeScale
		end
		end
	end
end

-- Precompute world-dependent noise + UVs. Runs at creation and on recenter.
function OceanRenderer:_refreshStatic(lod)
	local n = lod.vertCount
	local wobble = lod.wobble
	local foamNoise = lod.foamNoise
	local uvs = lod.uvs
	local baseX = lod.baseX
	local baseZ = lod.baseZ
	local ox, oz = lod.originX, lod.originZ
	local period = self.TexturePeriod
	local preset = self.PresetDef
	local noiseAmount = preset.foamNoiseAmount
	for j = 1, n do
		local wx = ox + baseX[j]
		local wz = oz + baseZ[j]
		wobble[j] = math.noise(wx * 0.038, wz * 0.038, 2.31) * 0.035
		local n1 = math.noise(wx * 0.115, wz * 0.115, 5.37)
		local n2 = math.noise(wx * 0.37, wz * 0.37, 9.13)
		local n3 = math.noise(wx * 0.80, wz * 0.80, 1.7)
		foamNoise[j] = (n1 * 0.58 + n2 * 0.30 + n3 * 0.12) * noiseAmount
		uvs[j] = Vector2.new(wx / period, wz / period)
	end
	lod.mesh:BatchSetValues(lod.uvIds, uvs)
	self:_buildVertexWaves(lod)
end

function OceanRenderer:_buildLOD(spec, presetDef, folder)
	local OceanWaves = self.OceanWaves
	local Config = self.Config
	local cells = spec.cells
	local size = spec.size
	local half = size * 0.5
	local cellSize = size / cells
	local row = cells + 1
	local vertCount = row * row

	local waves = buildWaveSet(OceanWaves, Config, presetDef)
	local cam = Workspace.CurrentCamera
	local camPos = if cam ~= nil then cam.CFrame.Position else Vector3.zero
	local originX = gridCellOrigin(camPos.X, cellSize)
	local originZ = gridCellOrigin(camPos.Z, cellSize)

	local baseX = table.create(vertCount)
	local baseZ = table.create(vertCount)
	local uvs = table.create(vertCount)
	local positions = table.create(vertCount)
	local normals = table.create(vertCount)
	local colors = table.create(vertCount)
	local alphas = table.create(vertCount, 1)
	local foam = table.create(vertCount, 0)
	local wobble = table.create(vertCount, 0)
	local foamNoise = table.create(vertCount, 0)

	for iz = 0, cells do
		local lz = -half + iz * cellSize
		for ix = 0, cells do
			local lx = -half + ix * cellSize
			local idx = iz * row + ix + 1
			baseX[idx] = lx
			baseZ[idx] = lz
		end
	end

	local lod = {
		spec = spec,
		waveSetBase = waves,
		originX = originX,
		originZ = originZ,
		baseX = baseX,
		baseZ = baseZ,
		uvs = uvs,
		positions = positions,
		normals = normals,
		colors = colors,
		foam = foam,
		wobble = wobble,
		foamNoise = foamNoise,
		vertCount = vertCount,
		lastUpdate = 0,
		lastAnimTime = 0,
		noiseDirty = true,
		cells = cells,
		cellSize = cellSize,
		half = half,
	}
	prepareWaveArrays(OceanWaves, lod, waves, spec.filterWavelength)
	-- Display foam uses the art-directed preset thresholds (the OceanWaves foam
	-- threshold/falloff above still controls the Jacobian foam source).
	lod.foamThreshold = presetDef.foamRimThreshold
	lod.foamStart = lod.foamThreshold * 0.55

	-- Initial geometry via the reference sampler (one-time startup cost; gives
	-- exact bounds and matches the shared math).
	local scratch = OceanWaves.newSampleTable()
	local keyX, keyY, keyZ = self.KeyX, self.KeyY, self.KeyZ
	local lut = self.RampLUT
	local totalAmp = lod.totalAmp
	for j = 1, vertCount do
		local wx = originX + baseX[j]
		local wz = originZ + baseZ[j]
		OceanWaves.sampleInto(scratch, waves, wx, wz, 0)
		positions[j] = Vector3.new(scratch.x - originX, scratch.y + spec.lift, scratch.z - originZ)
		local n = scratch.normal
		normals[j] = n
		local hn = 0.5 + 0.5 * clamp(scratch.y / lod.totalAmp / 0.55, -1, 1)
		local light = clamp01(n.X * keyX + n.Y * keyY + n.Z * keyZ)
		local t = clamp01(0.08 + 0.74 * hn + 0.40 * (light - 0.80))
		colors[j] = lut[1 + floor(t * 255)]
		uvs[j] = Vector2.new(wx / self.TexturePeriod, wz / self.TexturePeriod)
	end

	local mesh = AssetService:CreateEditableMesh()
	assert(mesh ~= nil, "CreateEditableMesh returned nil (EditableMesh memory budget?)")
	lod.mesh = mesh

	local vertexIds = mesh:BatchAdd(Enum.MeshAttribute.Vertex, positions)
	local normalIds = mesh:BatchAdd(Enum.MeshAttribute.Normal, normals)
	local colorIds = mesh:BatchAdd(Enum.MeshAttribute.Color, colors, alphas)
	local uvIds = mesh:BatchAdd(Enum.MeshAttribute.UV, uvs)
	lod.vertexIds = vertexIds
	lod.normalIds = normalIds
	lod.colorIds = colorIds
	lod.uvIds = uvIds

	local triFaces = {}
	local cornerVertexIndex = {}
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
				cornerVertexIndex[#cornerVertexIndex + 1] = { a, c, b }
				cornerVertexIndex[#cornerVertexIndex + 1] = { a, d, c }
			end
		end
	end
	local faceIds = mesh:BatchAdd(Enum.MeshAttribute.Face, triFaces)
	lod.faceIds = faceIds
	local cornerColorIds = table.create(#cornerVertexIndex)
	local cornerNormalIds = table.create(#cornerVertexIndex)
	local cornerUvIds = table.create(#cornerVertexIndex)
	for f = 1, #cornerVertexIndex do
		local ids = cornerVertexIndex[f]
		cornerColorIds[f] = { colorIds[ids[1]], colorIds[ids[2]], colorIds[ids[3]] }
		cornerNormalIds[f] = { normalIds[ids[1]], normalIds[ids[2]], normalIds[ids[3]] }
		cornerUvIds[f] = { uvIds[ids[1]], uvIds[ids[2]], uvIds[ids[3]] }
	end
	mesh:BatchSetFaceAttributes(faceIds, cornerColorIds)
	mesh:BatchSetFaceAttributes(faceIds, cornerNormalIds)
	mesh:BatchSetFaceAttributes(faceIds, cornerUvIds)

	local fidelity = spec.renderFidelity or Enum.RenderFidelity.Automatic
	local meshPart = AssetService:CreateMeshPartAsync(Content.fromObject(mesh), {
		CollisionFidelity = Enum.CollisionFidelity.Default,
		RenderFidelity = fidelity,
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
	if self.OverlayTemplate ~= nil and spec.name == "OceanNear" then
		local appearance = self.OverlayTemplate:Clone()
		appearance.Parent = meshPart
		lod.overlay = appearance
	end
	meshPart.Parent = folder
	lod.meshPart = meshPart
	lod.triCount = #triFaces

	-- Compute static noise/UV arrays once now that mesh exists.
	local savedOriginX, savedOriginZ = lod.originX, lod.originZ
	lod.originX = -1e9 -- force _refreshStatic not to skip; we call directly
	lod.originX = savedOriginX
	self:_refreshStatic(lod)
	lod.noiseDirty = false

	self.TotalVertices += vertCount
	self.TotalTriangles += lod.triCount
	return lod
end

-- Hot loop: specialized deep-water Gerstner evaluation for one LOD.
function OceanRenderer:_updateLOD(lod, time, dt, camPos, force)
	local spec = lod.spec
	local every = spec.updateEvery or 1
	local radius = spec.recenterRadius or 40
	local cellSize = lod.cellSize

	local newOriginX, newOriginZ = lod.originX, lod.originZ
	if abs(camPos.X - newOriginX) > radius then
		newOriginX = gridCellOrigin(camPos.X, cellSize)
	end
	if abs(camPos.Z - newOriginZ) > radius then
		newOriginZ = gridCellOrigin(camPos.Z, cellSize)
	end
	local moved = newOriginX ~= lod.originX or newOriginZ ~= lod.originZ

	if not force and not moved and (self.FrameCounter % every) ~= 0 then
		return
	end

	if moved then
		lod.originX = newOriginX
		lod.originZ = newOriginZ
		lod.meshPart.CFrame = CFrame.new(newOriginX, spec.lift, newOriginZ)
		self:_refreshStatic(lod)
	end

	local n = lod.vertCount
	local m = lod.waveCount
	local baseX = lod.baseX
	local baseZ = lod.baseZ
	local positions = lod.positions
	local normals = lod.normals
	local colors = lod.colors
	local foam = lod.foam
	local wobble = lod.wobble
	local foamNoise = lod.foamNoise
	local kdx = lod.kdx
	local kdz = lod.kdz
	local amp = lod.amp
	local hdx = lod.hdx
	local hdz = lod.hdz
	local akdx = lod.akdx
	local akdz = lod.akdz
	local sdx2 = lod.sdx2
	local sdz2 = lod.sdz2
	local sdxdz = lod.sdxdz
	local omegaScaled = lod.omegaScaled
	local phase = lod.phase
	local originPhase = lod.originPhase
	local ox, oz = lod.originX, lod.originZ
	for i = 1, m do
		originPhase[i] = phase[i] - omegaScaled[i] * time + kdx[i] * ox + kdz[i] * oz
	end

	local elapsed = time - lod.lastUpdate
	if lod.lastUpdate <= 0 or elapsed <= 0 or elapsed > 0.5 then
		elapsed = if dt > 0 then dt else 1 / 60
	end
	lod.lastUpdate = time
	local decay = exp(-elapsed / self.PresetDef.foamDecaySeconds)
	local foamBoost = self.FoamBoost
	local foamStart = lod.foamStart
	local foamThreshold = lod.foamThreshold
	local sourceFoamThreshold = lod.sourceFoamThreshold
	local sourceFoamFalloff = lod.sourceFoamFalloff
	local foamWidth = self.PresetDef.foamRimWidth
	local maxFoamOpacity = self.MaxFoamOpacity
	local rampLUT = self.RampLUT
	local foamLUT = self.FoamLUT
	local keyX, keyY, keyZ = self.KeyX, self.KeyY, self.KeyZ
	local invHeightScale = lod.invHeightScale
	local lift = spec.lift
	local doColor = (spec.name ~= "OceanNear") or (self.FrameCounter % 2 == 0)
	local shallowThreshold = self.Config.ShallowDepthThreshold or 14
	local shallowFoamBoost = self.PresetDef.shallowFoamBoost or 1.0
	local palette = self.Config.Palette
	local animTime = time - self.DisplayEpoch
	local vAmp, vHdx, vHdz = lod.vAmp, lod.vHdx, lod.vHdz
	local vAkdx, vAkdz = lod.vAkdx, lod.vAkdz
	local vSdx2, vSdz2, vSdxdz = lod.vSdx2, lod.vSdz2, lod.vSdxdz
	local vPhase, vOmegaScaled = lod.vPhase, lod.vOmegaScaled
	local depths = lod.depth
	local usePV = lod.usePerVertex or {}
	local ox, oz = lod.originX, lod.originZ
	for i = 1, m do
		originPhase[i] = phase[i] - omegaScaled[i] * time + kdx[i] * ox + kdz[i] * oz
	end

	for j = 1, n do
		local lx = baseX[j]
		local lz = baseZ[j]
		local wx = ox + lx
		local wz = oz + lz
		local depth = depths[j] or 1000.0
		local dispX, dispZ, y = 0.0, 0.0, 0.0
		local yx, yz = 0.0, 0.0
		local xx, xz, zz = 1.0, 0.0, 1.0
		if usePV[j] then
			local baseIdx = (j - 1) * m
			for i = 1, m do
				local idx = baseIdx + i
				local theta = vPhase[idx] - vOmegaScaled[idx] * time
				local sn = sin(theta)
				local cs = cos(theta)
				dispX += vHdx[idx] * cs
				dispZ += vHdz[idx] * cs
				y += vAmp[idx] * sn
				yx += vAkdx[idx] * cs
				yz += vAkdz[idx] * cs
				xx -= vSdx2[idx] * sn
				xz -= vSdxdz[idx] * sn
				zz -= vSdz2[idx] * sn
			end
		else
			for i = 1, m do
				local theta = kdx[i] * lx + kdz[i] * lz + originPhase[i]
				local sn = sin(theta)
				local cs = cos(theta)
				dispX += hdx[i] * cs
				dispZ += hdz[i] * cs
				y += amp[i] * sn
				yx += akdx[i] * cs
				yz += akdz[i] * cs
				xx -= sdx2[i] * sn
				xz -= sdxdz[i] * sn
				zz -= sdz2[i] * sn
			end
		end

		-- Normal = normalize(cross(dP/dz, dP/dx)), zx == xz.
		local nx = yz * xz - zz * yx
		local ny = zz * xx - xz * xz
		local nz = xz * yx - yz * xx
		local invLen = 1.0 / sqrt(nx * nx + ny * ny + nz * nz)
		local ux, uy, uz = nx * invLen, ny * invLen, nz * invLen
		positions[j] = Vector3.new(lx + dispX, y + lift, lz + dispZ)
		normals[j] = Vector3.new(ux, uy, uz)

		-- Jacobian foam source + shoreline foam source.
		local jacobian = xx * zz - xz * xz
		local src = 0.0
		if jacobian < sourceFoamThreshold then
			local ft = (sourceFoamThreshold - jacobian) / sourceFoamFalloff
			if ft > 1 then
				ft = 1
			end
			src = ft * ft * (3 - 2 * ft)
		end
		if depth < 2.4 then
			local shoreFalloff = 1.0 - smoothstep(0.45, 2.4, depth)
			local breathe = 0.66 + 0.34 * sin(animTime * 1.05 + wx * 0.21 + wz * 0.17)
			local shoreSrc = shoreFalloff * breathe * shallowFoamBoost
			if shoreSrc > src then
				src = shoreSrc
			end
		end
		local f = foam[j] * decay
		local boosted = src * foamBoost
		if boosted > f then
			f = boosted
		end
		foam[j] = f

		if doColor then
			-- Colour ramp via LUT.
			local hn = 0.5 + 0.5 * clamp(y * invHeightScale, -1, 1)
			local light = clamp(ux * keyX + uy * keyY + uz * keyZ, 0, 1)
			local t = 0.08 + 0.74 * hn + 0.40 * (light - 0.80) + wobble[j]
			if t < 0 then
				t = 0
			elseif t > 1 then
				t = 1
			end
			local color = rampLUT[1 + floor(t * 255)]

			-- Shallow turquoise palette blending near the island shore.
			if depth < shallowThreshold then
				local shallowMix = 1.0 - smoothstep(1.0, shallowThreshold, depth)
				if shallowMix > 0.001 then
					local sd = clamp(depth / shallowThreshold, 0, 1)
					local shallowT = clamp(0.34 + 0.46 * (1 - sd) + (light - 0.80) * 0.34, 0, 1)
					local sc
					if shallowT < 0.5 then
						sc = palette.ShallowTealLight:Lerp(palette.ShallowTeal, shallowT * 2)
					else
						sc = palette.ShallowTeal:Lerp(palette.ShallowTealDeep, (shallowT - 0.5) * 2)
					end
					sc = sc:Lerp(palette.CausticLightTeal, clamp((light - 0.68) * 1.6, 0, 1) * 0.55)
					color = color:Lerp(sc, shallowMix * 0.90)
				end
			end

			-- Foam blend (only evaluated for foam-bearing vertices).
			if f > foamStart then
				local raw = (f * foamBoost - foamThreshold + foamNoise[j]) / foamWidth
				if raw > 0 then
					if raw > 1 then
						raw = 1
					end
					local fo = raw * raw * (3 - 2 * raw)
					if fo > 0.002 then
						local fi = 1 + floor(fo * 14.99)
						color = color:Lerp(foamLUT[fi], fo * maxFoamOpacity)
					end
				end
			end
			colors[j] = color
		end
	end
	lod.mesh:BatchSetValues(lod.vertexIds, positions)
	lod.mesh:BatchSetValues(lod.normalIds, normals)
	if doColor then
		lod.mesh:BatchSetValues(lod.colorIds, colors)
	end
end

function OceanRenderer:update(dt)
	if not self.Running then
		return
	end
	local cam = Workspace.CurrentCamera
	if cam == nil then
		return
	end
	self.FrameCounter += 1
	if dt > 0 then
		local instFps = 1 / dt
		self.SmoothedFps = self.SmoothedFps * 0.92 + instFps * 0.08
	end
	local t0 = os.clock()
	local time = Workspace:GetServerTimeNow()
	local camPos = cam.CFrame.Position
	for i = 1, #self.LODs do
		local lod = self.LODs[i]
		local l0 = os.clock()
		self:_updateLOD(lod, time, dt, camPos, false)
		lod.lastMs = (os.clock() - l0) * 1000
	end
	local elapsedMs = (os.clock() - t0) * 1000
	self.LastUpdateMs = elapsedMs
	self.SmoothedUpdateMs = if self.SmoothedUpdateMs == 0 then elapsedMs else self.SmoothedUpdateMs * 0.9 + elapsedMs * 0.1
	if self.OnAfterUpdate ~= nil then
		self.OnAfterUpdate(self, time, dt)
	end
end

function OceanRenderer:setPreset(name)
	if self.Config.Presets[name] == nil then
		return false
	end
	self.PresetName = name
	self.PresetDef = self.Config.Presets[name]
	local cam = Workspace.CurrentCamera
	local camPos = if cam ~= nil then cam.CFrame.Position else Vector3.zero
	for i = 1, #self.LODs do
		local lod = self.LODs[i]
		local waves = buildWaveSet(self.OceanWaves, self.Config, self.PresetDef)
		lod.waveSetBase = waves
		prepareWaveArrays(self.OceanWaves, lod, waves, lod.spec.filterWavelength)
		lod.foamThreshold = self.PresetDef.foamRimThreshold
		lod.foamStart = lod.foamThreshold * 0.55
		for j = 1, lod.vertCount do
			lod.foam[j] = 0
		end
		self:_refreshStatic(lod)
		self:_updateLOD(lod, Workspace:GetServerTimeNow(), 1 / 60, camPos, true)
	end
	return true
end

-- Verify the optimized hot-loop math (deep + shallow + shoreline) against
-- OceanWaves.sampleSurface at both random points and forced near-shore points.
function OceanRenderer:verifySampler(samples)
	samples = samples or 40
	local lod = self.LODs[1]
	if lod == nil then
		return { ok = false, reason = "not started" }
	end
	local OceanWaves = self.OceanWaves
	local scratch = OceanWaves.newSampleTable()
	local time = Workspace:GetServerTimeNow()
	local m = lod.waveCount
	local kdx, kdz, amp, hdx, hdz, akdx, akdz = lod.kdx, lod.kdz, lod.amp, lod.hdx, lod.hdz, lod.akdx, lod.akdz
	local sdx2, sdz2, sdxdz, phase, omegaScaled = lod.sdx2, lod.sdz2, lod.sdxdz, lod.phase, lod.omegaScaled
	local wK, wDirX, wDirZ, wAmp, wSteep, wOmega, wPhase = lod.wK, lod.wDirX, lod.wDirZ, lod.wAmp, lod.wSteep, lod.wOmega, lod.wPhase
	local shoalTrans, maxGain, steepBoost = lod.shoalTransition, lod.maxShoalGain, lod.shoalSteepnessBoost
	local maxSteep, perCap, baseSteepSum, grav = lod.maxSteepness, lod.perWaveSteepnessCap, lod.baseSteepnessSum, lod.gravity
	local tScaled = time * lod.timeScale
	local ox, oz = lod.originX, lod.originZ
	local originPhase = lod.originPhase
	for i = 1, m do
		originPhase[i] = phase[i] - omegaScaled[i] * time + kdx[i] * ox + kdz[i] * oz
	end
	local depthFn = self.DepthFunction
	local shallowCutoff = lod.dispCutoff or lod.shallowCutoff or 0
	local function evalFast(wx, wz)
		local lx, lz = wx - ox, wz - oz
		local depth = 1000.0
		if depthFn ~= nil then
			depth = depthFn(wx, wz)
		end
		local dispX, dispZ, y = 0.0, 0.0, 0.0
		local yx, yz = 0.0, 0.0
		local xx, xz, zz = 1.0, 0.0, 1.0
		if depthFn ~= nil and shallowCutoff > 0 and depth < shallowCutoff then
			local rawSteepSum, maxShoal, anyShoal = 0.0, 0.0, false
			for i = 1, m do
				local kd = wK[i] * depth
				if kd < shoalTrans then
					local shoal = smoothstep01(1.0 - kd / shoalTrans)
					local ampGain = 1.0 + (maxGain - 1.0) * shoal
					local steepGain = 1.0 + steepBoost * shoal
					rawSteepSum += wSteep[i] * ampGain * steepGain
					if shoal > maxShoal then
						maxShoal = shoal
					end
					anyShoal = true
				else
					rawSteepSum += wSteep[i]
				end
			end
			local steepScale = 1.0
			if anyShoal and rawSteepSum > 0.0 and maxShoal > 0.0 then
				local allowed = baseSteepSum + (maxSteep - baseSteepSum) * maxShoal
				if rawSteepSum > allowed then
					steepScale = allowed / rawSteepSum
				end
			end
			for i = 1, m do
				local k = wK[i]
				local kd = k * depth
				local A = wAmp[i]
				local st = wSteep[i]
				if kd < shoalTrans then
					local shoal = smoothstep01(1.0 - kd / shoalTrans)
					local ampGain = 1.0 + (maxGain - 1.0) * shoal
					local steepGain = 1.0 + steepBoost * shoal
					A *= ampGain
					st = math.min(st * ampGain * steepGain * steepScale, perCap)
				elseif steepScale < 1.0 then
					st = math.min(st * steepScale, perCap)
				end
				local horiz = st / k
				local omega = if kd >= 20.0 then wOmega[i] else sqrt(grav * k * math.tanh(kd))
				local dxd, dzd = wDirX[i], wDirZ[i]
				local theta = k * (dxd * wx + dzd * wz) - omega * tScaled + wPhase[i]
				local sn = sin(theta)
				local cs = cos(theta)
				dispX += horiz * dxd * cs
				dispZ += horiz * dzd * cs
				y += A * sn
				xx -= st * sn * dxd * dxd
				xz -= st * sn * dxd * dzd
				zz -= st * sn * dzd * dzd
				local akcs = A * k * cs
				yx += akcs * dxd
				yz += akcs * dzd
			end
		else
			for i = 1, m do
				local theta = kdx[i] * lx + kdz[i] * lz + originPhase[i]
				local sn = sin(theta)
				local cs = cos(theta)
				dispX += hdx[i] * cs
				dispZ += hdz[i] * cs
				y += amp[i] * sn
				yx += akdx[i] * cs
				yz += akdz[i] * cs
				xx -= sdx2[i] * sn
				xz -= sdxdz[i] * sn
				zz -= sdz2[i] * sn
			end
		end
		return lx + dispX, y, lz + dispZ, yx, yz, xx, xz, zz, depth
	end

	local maxPosErr, maxNormalErr, maxJErr, maxFoamErr = 0, 0, 0, 0
	local worst = nil
	local points = {}
	local state = 123456789
	local half = lod.half - 2
	for _ = 1, samples do
		state = (state * 1664525 + 1013904223) % 4294967296
		local lx = ((state / 4294967296) * 2 - 1) * half
		state = (state * 1664525 + 1013904223) % 4294967296
		local lz = ((state / 4294967296) * 2 - 1) * half
		points[#points + 1] = Vector2.new(ox + lx, oz + lz)
	end
	-- Force samples across the island shoaling ring and shoreline.
	local island = self.Config.Island
	if island ~= nil then
		for k = 1, 12 do
			local ang = (k / 12) * math.pi * 2
			local rr = island.ShoreRadius + 1.0 + 12.0 * ((k * 5) % 12) / 12
			local wx = island.CenterX + math.cos(ang) * rr
			local wz = island.CenterZ + math.sin(ang) * rr
			if math.abs(wx - ox) < half and math.abs(wz - oz) < half then
				points[#points + 1] = Vector2.new(wx, wz)
			end
		end
	end
	for s = 1, #points do
		local wx, wz = points[s].X, points[s].Y
		OceanWaves.sampleInto(scratch, lod.waveSetBase, wx, wz, time)
		local refX, refY, refZ = scratch.x - ox, scratch.y, scratch.z - oz
		local refN = scratch.normal
		local refJ, refFoam = scratch.jacobian, scratch.foamSource
		local fx, fy, fz, yx, yz, xx, xz, zz, depth = evalFast(wx, wz)
		local nx = yz * xz - zz * yx
		local ny = zz * xx - xz * xz
		local nz = xz * yx - yz * xx
		local invLen = 1.0 / sqrt(nx * nx + ny * ny + nz * nz)
		local dxErr = fx - refX
		local dyErr = fy - refY
		local dzErr = fz - refZ
		local posErr = sqrt(dxErr * dxErr + dyErr * dyErr + dzErr * dzErr)
		local nErr = sqrt((nx * invLen - refN.X) ^ 2 + (ny * invLen - refN.Y) ^ 2 + (nz * invLen - refN.Z) ^ 2)
		local J = xx * zz - xz * xz
		local JErr = abs(J - refJ)
		local srcThreshold = lod.waveSetBase.config.foamThreshold
		local srcFalloff = math.max(lod.waveSetBase.config.foamFalloff, 1.0e-4)
		local fastFoam = 0.0
		if J < srcThreshold then
			local ft = math.clamp((srcThreshold - J) / srcFalloff, 0, 1)
			fastFoam = ft * ft * (3 - 2 * ft)
		end
		local foamErr = abs(fastFoam - refFoam)
		if posErr > maxPosErr then
			maxPosErr = posErr
			worst = { wx = wx, wz = wz, depth = depth, refY = refY, fastY = fy, refX = refX, fastX = fx, refZ = refZ, fastZ = fz }
		end
		if nErr > maxNormalErr then maxNormalErr = nErr end
		if JErr > maxJErr then maxJErr = JErr end
		if foamErr > maxFoamErr then maxFoamErr = foamErr end
	end
	return {
		ok = maxPosErr < 1e-3 and maxNormalErr < 1e-3 and maxJErr < 1e-3 and maxFoamErr < 1e-3,
		maxPosErr = maxPosErr,
		maxNormalErr = maxNormalErr,
		maxJErr = maxJErr,
		maxFoamErr = maxFoamErr,
		samples = #points,
		waveCount = m,
		worst = worst,
	}
end

function OceanRenderer:start()
	if self.Running then
		return
	end
	self.Running = true
	self.DisplayEpoch = Workspace:GetServerTimeNow()
	local folder = Instance.new("Folder")
	folder.Name = "OceanClient_" .. tostring(self.Seed)
	folder.Parent = Workspace
	self.Folder = folder
	local specs = if self.Mobile then self.Config.MobileLODs else self.Config.LODs
	for i = 1, #specs do
		self.LODs[i] = self:_buildLOD(specs[i], self.PresetDef, folder)
	end
	local cam = Workspace.CurrentCamera
	local camPos = if cam ~= nil then cam.CFrame.Position else Vector3.zero
	local now = Workspace:GetServerTimeNow()
	for i = 1, #self.LODs do
		self:_updateLOD(self.LODs[i], now, 1 / 60, camPos, true)
	end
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
		if lod.meshPart ~= nil then
			lod.meshPart:Destroy()
		end
		if lod.mesh ~= nil then
			lod.mesh:Destroy()
		end
	end
	self.LODs = {}
	if self.Folder ~= nil then
		self.Folder:Destroy()
		self.Folder = nil
	end
end

function OceanRenderer:getStats()
	local near = self.LODs[1]
	return {
		preset = self.PresetName,
		updateMs = self.SmoothedUpdateMs,
		lastUpdateMs = self.LastUpdateMs,
		fps = self.SmoothedFps,
		totalVertices = self.TotalVertices,
		totalTriangles = self.TotalTriangles,
		nearVertices = if near ~= nil then near.vertCount else 0,
		nearTriangles = if near ~= nil then near.triCount else 0,
		lodCount = #self.LODs,
		nearSize = if near ~= nil then near.half * 2 else 0,
		waveCount = if near ~= nil then near.waveCount else 0,
		nearMs = if self.LODs[1] ~= nil then self.LODs[1].lastMs or 0 else 0,
		midMs = if self.LODs[2] ~= nil then self.LODs[2].lastMs or 0 else 0,
		farMs = if self.LODs[3] ~= nil then self.LODs[3].lastMs or 0 else 0,
	}
end

return OceanRenderer
