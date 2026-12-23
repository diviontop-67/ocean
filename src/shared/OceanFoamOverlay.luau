--!nonstrict
--[[
OceanFoamOverlay - lightweight dynamic painted foam arcs / cracks.

Instead of expensive grid-wide contour tracing, each update picks the strongest
foam cells on the Near mesh and writes short, jagged, tapered white-cyan ribbons
across those cells (following the local foam gradient). Fixed ribbon pool:
36 strips x 6 points x 2 sides = 432 vertices, 360 triangles. Very cheap.

Foam buffers come from the Jacobian feedback buffer in OceanRenderer; shoreline
foam is injected into the same buffer by the renderer near the island.
]]

local Workspace = game:GetService("Workspace")
local AssetService = game:GetService("AssetService")

local OceanFoamOverlay = {}
OceanFoamOverlay.__index = OceanFoamOverlay

local MAX_STRIPS = 36
local MAX_POINTS = 6
local RIM_STRIPS = 22
local CRACK_STRIPS = 12

local function hash01(n)
	local x = (n * 1103515245 + 12345) % 2147483648
	x = (x * 1103515245 + 12345) % 2147483648
	return (x % 10000) / 10000
end

function OceanFoamOverlay.new(nearLod, config, options)
	options = options or {}
	local self = setmetatable({}, OceanFoamOverlay)
	self.Near = nearLod
	self.Config = config
	self.Folder = options.folder or Workspace
	self.RimLevel = options.rimLevel or 0.50
	self.CrackLevel = options.crackLevel or 0.74
	self.RimWidth = options.rimWidth or 0.46
	self.CrackWidth = options.crackWidth or 0.15
	self.UpdateInterval = options.updateInterval or 0.18
	self.LastUpdateAnimTime = -1e9
	self.Enabled = true
	self.Strips = 0
	self.LastMs = 0
	self.Stats = {
		foamCells = 0,
		rimStrips = 0,
		crackStrips = 0,
		foamMax = 0,
		foamAvg = 0,
		foamHigh = 0,
	}
	self.Candidates = {}
	self:_build()
	return self
end

function OceanFoamOverlay:_build()
	local nVertices = MAX_STRIPS * MAX_POINTS * 2
	local positions = table.create(nVertices, Vector3.new(0, -200, 0))
	local normals = table.create(nVertices, Vector3.new(0, 1, 0))
	local colors = table.create(nVertices, Color3.fromRGB(242, 250, 251))
	local alphas = table.create(nVertices, 1)
	local triIndices = {}
	for s = 0, MAX_STRIPS - 1 do
		local base = s * MAX_POINTS * 2
		for p = 0, MAX_POINTS - 2 do
			local i0 = base + p * 2 + 1
			local i1 = i0 + 1
			local j0 = i0 + 2
			local j1 = i1 + 2
			triIndices[#triIndices + 1] = { i0, j0, i1 }
			triIndices[#triIndices + 1] = { i1, j0, j1 }
		end
	end
	local mesh = AssetService:CreateEditableMesh()
	assert(mesh ~= nil, "OceanFoamOverlay: CreateEditableMesh returned nil")
	self.mesh = mesh
	local vertexIds = mesh:BatchAdd(Enum.MeshAttribute.Vertex, positions)
	local faceLists = table.create(#triIndices)
	for f = 1, #triIndices do
		local t = triIndices[f]
		faceLists[f] = { vertexIds[t[1]], vertexIds[t[2]], vertexIds[t[3]] }
	end
	local faceIds = mesh:BatchAdd(Enum.MeshAttribute.Face, faceLists)
	local normalIds = mesh:BatchAdd(Enum.MeshAttribute.Normal, normals)
	local colorIds = mesh:BatchAdd(Enum.MeshAttribute.Color, colors, alphas)
	local cornerNormals = table.create(#triIndices)
	local cornerColors = table.create(#triIndices)
	for f = 1, #triIndices do
		local t = triIndices[f]
		cornerNormals[f] = { normalIds[t[1]], normalIds[t[2]], normalIds[t[3]] }
		cornerColors[f] = { colorIds[t[1]], colorIds[t[2]], colorIds[t[3]] }
	end
	mesh:BatchSetFaceAttributes(faceIds, cornerNormals)
	mesh:BatchSetFaceAttributes(faceIds, cornerColors)

	local meshPart = AssetService:CreateMeshPartAsync(Content.fromObject(mesh), {
		CollisionFidelity = Enum.CollisionFidelity.Default,
		RenderFidelity = Enum.RenderFidelity.Automatic,
	})
	meshPart.Name = "OceanFoamRibbons"
	meshPart.Anchored = true
	meshPart.CanCollide = false
	meshPart.CanQuery = false
	meshPart.CanTouch = false
	meshPart.CastShadow = false
	meshPart.Material = Enum.Material.Neon
	meshPart.Color = Color3.fromRGB(255, 255, 255)
	meshPart.Reflectance = 0
	meshPart.Transparency = 0
	pcall(function()
		meshPart.DoubleSided = true
	end)
	meshPart.CFrame = CFrame.new()
	meshPart.Parent = self.Folder
	self.meshPart = meshPart
	self.vertexIds = vertexIds
	self.normalIds = normalIds
	self.colorIds = colorIds
	self.positions = table.create(nVertices, Vector3.new(0, -200, 0))
	self.normals = table.create(nVertices, Vector3.new(0, 1, 0))
	self.colors = table.create(nVertices, Color3.fromRGB(242, 250, 251))
end

-- Write one jagged ribbon crossing cell (ix, iz) following local foam gradient.
function OceanFoamOverlay:_writeCellStrip(stripIdx, ix, iz, avgFoam, isCrack, timeBucket)
	local near = self.Near
	local row = near.cells + 1
	local a = iz * row + ix + 1
	local b = a + 1
	local c = a + row
	local d = c + 1
	local foam = near.foam
	local pos = near.positions
	local nrm = near.normals
	local ox, oz = near.originX, near.originZ
	local base = stripIdx * MAX_POINTS * 2
	local positions = self.positions
	local normals = self.normals
	local colors = self.colors
	local seed = (ix * 73856093 + iz * 19349663 + (if isCrack then 7777 else 0)) % 1000000
	local fA, fB, fC, fD = foam[a], foam[b], foam[c], foam[d]
	-- foam gradient in X/Z -> contour tangent is perpendicular
	local gx = ((fB + fC) - (fA + fD)) * 0.5
	local gz = ((fD + fC) - (fA + fB)) * 0.5
	local tx, tz
	local gl = math.sqrt(gx * gx + gz * gz)
	if gl > 1e-4 then
		tx, tz = gz / gl, -gx / gl
	else
		local ang = hash01(seed) * math.pi * 2
		tx, tz = math.cos(ang), math.sin(ang)
	end
	-- Randomly flip direction for variety
	if hash01(seed + 19) < 0.5 then
		tx, tz = -tx, -tz
	end
	local bend = (hash01(seed + 31) - 0.5) * 0.34
	local widthBase = if isCrack then self.CrackWidth else self.RimWidth
	local n = MAX_POINTS
	-- Precompute point positions/offsets
	local pts = {}
	local pn = {}
	local fvals = {}
	for p = 1, n do
		local t = (p - 1) / (n - 1) * 2 - 1 -- -1..1
		local taper = 1 - 0.65 * (math.abs(t) ^ 2)
		local u = 0.5 + t * tx * 0.44 + bend * (t * t - 0.33) * (-tz)
		local v = 0.5 + t * tz * 0.44 + bend * (t * t - 0.33) * tx
		-- jagged edge wobble
		local wob = (hash01(seed + p * 131) - 0.5) * (if isCrack then 0.05 else 0.15) * taper
		u = math.clamp(u + wob * (-tz), 0.04, 0.96)
		v = math.clamp(v + wob * tx, 0.04, 0.96)
		-- bilinear interpolation across the cell corners (A,B,D,C)
		local w00 = (1 - u) * (1 - v)
		local w10 = u * (1 - v)
		local w01 = (1 - u) * v
		local w11 = u * v
		local lp = pos[a] * w00 + pos[b] * w10 + pos[c] * w01 + pos[d] * w11
		local ln = nrm[a] * w00 + nrm[b] * w10 + nrm[c] * w01 + nrm[d] * w11
		if ln.Magnitude > 1e-4 then
			ln = ln.Unit
		else
			ln = Vector3.new(0, 1, 0)
		end
		local f = fA * w00 + fB * w10 + fC * w01 + fD * w11
		pts[p] = Vector3.new(ox + lp.X, lp.Y, oz + lp.Z)
		pn[p] = ln
		fvals[p] = f
	end

	local lift = if isCrack then 0.12 else 0.18
	for p = 1, MAX_POINTS do
		local idxL = base + (p - 1) * 2 + 1
		local idxR = idxL + 1
		if p > n then
			positions[idxL] = Vector3.new(0, -200, 0)
			positions[idxR] = Vector3.new(0, -200, 0)
			normals[idxL] = Vector3.new(0, 1, 0)
			normals[idxR] = Vector3.new(0, 1, 0)
			colors[idxL] = Color3.fromRGB(242, 250, 251)
			colors[idxR] = Color3.fromRGB(242, 250, 251)
		else
			local pcur = pts[p]
			local px, pz
			if p == 1 then
				px = pts[2].X - pcur.X
				pz = pts[2].Z - pcur.Z
			elseif p == n then
				px = pcur.X - pts[p - 1].X
				pz = pcur.Z - pts[p - 1].Z
			else
				px = pts[p + 1].X - pts[p - 1].X
				pz = pts[p + 1].Z - pts[p - 1].Z
			end
			local ln = math.sqrt(px * px + pz * pz)
			if ln < 1e-4 then
				px, pz, ln = 1, 0, 1
			end
			local perpX, perpZ = -pz / ln, px / ln
			local tAbs = math.abs((p - 1) / (n - 1) * 2 - 1)
			local taper = 1 - 0.72 * (tAbs ^ 2)
			local tooth = 0.52 + 1.02 * hash01(seed + p * 977)
			local w = widthBase * taper * tooth * (if isCrack then (0.6 + 0.6 * fvals[p]) else (0.70 + 0.55 * math.clamp(fvals[p], 0, 1)))
			local cy = pcur.Y + lift
			positions[idxL] = Vector3.new(pcur.X + perpX * w, cy, pcur.Z + perpZ * w)
			positions[idxR] = Vector3.new(pcur.X - perpX * w, cy, pcur.Z - perpZ * w)
			normals[idxL] = pn[p]
			normals[idxR] = pn[p]
			local isTip = (p == 1 or p == n)
			if isCrack then
				local col = if isTip then Color3.fromRGB(154, 250, 241) else Color3.fromRGB(242, 250, 251)
				colors[idxL] = col
				colors[idxR] = col
			else
				local col
				if isTip then
					col = Color3.fromRGB(224, 250, 255)
				elseif tooth > 1.18 then
					col = Color3.fromRGB(255, 255, 255)
				elseif hash01(seed + p * 61) < 0.22 then
					col = Color3.fromRGB(154, 250, 241)
				else
					col = Color3.fromRGB(242, 250, 251)
				end
				colors[idxL] = col
				colors[idxR] = col
			end
		end
	end
end

function OceanFoamOverlay:update(animTime)
	if not self.Enabled then
		return
	end
	if animTime >= self.LastUpdateAnimTime and (animTime - self.LastUpdateAnimTime) < self.UpdateInterval then
		return
	end
	self.LastUpdateAnimTime = animTime
	local tStart = os.clock()
	local near = self.Near
	if near == nil then
		return
	end
	local cells = near.cells
	local row = cells + 1
	local foam = near.foam
	local ox, oz = near.originX, near.originZ
	local timeBucket = math.floor(animTime * 1.5)

	local sumFoam, maxFoam, highFoam = 0, 0, 0
	for j = 1, near.vertCount do
		local f = foam[j]
		sumFoam += f
		if f > maxFoam then
			maxFoam = f
		end
		if f > 0.30 then
			highFoam += 1
		end
	end
	self.Stats.foamMax = maxFoam
	self.Stats.foamAvg = sumFoam / near.vertCount
	self.Stats.foamHigh = highFoam

	-- Collect rim and crack candidates (strong foam cells).
	local rimC = {}
	local crackC = {}
	local rimLevel = self.RimLevel
	local crackLevel = self.CrackLevel
	for iz = 0, cells - 1 do
		for ix = 0, cells - 1 do
			local a = iz * row + ix + 1
			local b = a + 1
			local c = a + row
			local d = c + 1
			local avg = (foam[a] + foam[b] + foam[c] + foam[d]) * 0.25
			if avg > rimLevel then
				local score = avg + 0.16 * hash01(ix * 97 + iz * 131 + timeBucket * 37)
				-- Gaps / drifting breaks
				if hash01(ix * 53 + iz * 71 + timeBucket * 13) > 0.16 then
					rimC[#rimC + 1] = { score = score, ix = ix, iz = iz, avg = avg }
				end
				if avg > crackLevel then
					crackC[#crackC + 1] = { score = avg, ix = ix, iz = iz, avg = avg }
				end
			end
		end
	end
	local function topK(list, k)
		table.sort(list, function(u, v)
			return u.score > v.score
		end)
		while #list > k do
			table.remove(list)
		end
	end
	topK(rimC, RIM_STRIPS)
	topK(crackC, CRACK_STRIPS)

	-- Reset pool.
	local positions = self.positions
	local normals = self.normals
	local colors = self.colors
	for i = 1, #positions do
		positions[i] = Vector3.new(0, -200, 0)
		normals[i] = Vector3.new(0, 1, 0)
		colors[i] = Color3.fromRGB(242, 250, 251)
	end

	local strip = 0
	local rimUsed, crackUsed = 0, 0
	local usedCells = {}
	for i = 1, #rimC do
		if strip >= MAX_STRIPS then
			break
		end
		local cand = rimC[i]
		self:_writeCellStrip(strip, cand.ix, cand.iz, cand.avg, false, timeBucket)
		usedCells[cand.iz * cells + cand.ix] = true
		strip += 1
		rimUsed += 1
	end
	for i = 1, #crackC do
		if strip >= MAX_STRIPS then
			break
		end
		local cand = crackC[i]
		if not usedCells[cand.iz * cells + cand.ix] then
			self:_writeCellStrip(strip, cand.ix, cand.iz, cand.avg, true, timeBucket)
			strip += 1
			crackUsed += 1
		end
	end
	self.Strips = strip
	self.Stats.rimStrips = rimUsed
	self.Stats.crackStrips = crackUsed
	self.Stats.foamCells = #rimC + #crackC

	self.mesh:BatchSetValues(self.vertexIds, positions)
	self.mesh:BatchSetValues(self.normalIds, normals)
	self.mesh:BatchSetValues(self.colorIds, colors)
	self.LastMs = (os.clock() - tStart) * 1000
end

function OceanFoamOverlay:destroy()
	if self.meshPart ~= nil then
		self.meshPart:Destroy()
		self.meshPart = nil
	end
	if self.mesh ~= nil then
		self.mesh:Destroy()
		self.mesh = nil
	end
end

return OceanFoamOverlay
