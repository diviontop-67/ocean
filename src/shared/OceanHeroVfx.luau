--!nonstrict
--[[
OceanHeroVfx - procedural anime-style breaking wave curls ("hero waves"),
with cel-shaded vertex colour layers, white-cyan painted highlights and
spray/sparkle ParticleEmitters.

Each curl is a single EditableMesh sheet (about 620 triangles) built from a
profile curve: steep rising back face -> overhanging lip curl. Colors follow
the anime water direction: deep navy/royal underside, brilliant ocean blue body,
cyan lit crest, white-mint lip foam and broken highlight strokes.

Runs on the client only, rides the shared OceanWaves height field, and cleans up
all instances on destroy().
]]

local Workspace = game:GetService("Workspace")
local AssetService = game:GetService("AssetService")

local OceanHeroVfx = {}
OceanHeroVfx.__index = OceanHeroVfx

local function clamp01(x)
	if x < 0 then
		return 0
	elseif x > 1 then
		return 1
	end
	return x
end

local function smoothstep(e0, e1, x)
	local t = clamp01((x - e0) / (e1 - e0))
	return t * t * (3 - 2 * t)
end

local function bezier3(a, b, c, d, t)
	local u = 1 - t
	return a * (u * u * u) + b * (3 * u * u * t) + c * (3 * u * t * t) + d * (t * t * t)
end

local function hash01(n)
	local x = (n * 1103515245 + 12345) % 2147483648
	x = (x * 1103515245 + 12345) % 2147483648
	return (x % 10000) / 10000
end

-- Ramp helper: dark trough -> lit crest using the shared palette tokens.
local function rampColor(palette, t)
	t = clamp01(t)
	if t < 0.18 then
		return palette.AbyssNavy:Lerp(palette.DeepBlue, t / 0.18)
	elseif t < 0.46 then
		return palette.DeepBlue:Lerp(palette.MidBlue, (t - 0.18) / 0.28)
	elseif t < 0.72 then
		return palette.MidBlue:Lerp(palette.SkyCyan, (t - 0.46) / 0.26)
	elseif t < 0.90 then
		return palette.SkyCyan:Lerp(palette.LightCyan, (t - 0.72) / 0.18)
	end
	return palette.LightCyan:Lerp(palette.MintPale, (t - 0.90) / 0.10)
end

-- Profile curve in (q = forward +Z, y = up) for one curl.
local function curlProfile(t, H, R, qCenter, yCenter)
	-- Arc starts at 135 degrees (upper back of curl) and sweeps to -48 deg (lip).
	local phiStart = math.rad(135)
	local phiEnd = math.rad(-48)
	local bq = qCenter + R * math.cos(phiStart)
	local by = yCenter + R * math.sin(phiStart)
	local tJoin = 0.48
	if t <= tJoin then
		local u = t / tJoin
		local A_q, A_y = -0.62 * H, -0.28 * H
		local C1_q, C1_y = -0.52 * H, 0.44 * H
		local C2_q, C2_y = -0.16 * H, 0.97 * H
		-- cubic Bezier from base to arc start
		local q = bezier3(A_q, C1_q, C2_q, bq, u)
		local y = bezier3(A_y, C1_y, C2_y, by, u)
		return q, y
	end
	local u = (t - tJoin) / (1 - tJoin)
	local phi = phiStart + (phiEnd - phiStart) * u
	return qCenter + R * math.cos(phi), yCenter + R * math.sin(phi)
end

local function rngHalfWidth(h)
	return 0.35 + 0.65 * h
end

local function buildCurlMesh(palette, params)
	local H = params.height or 10
	local W = params.width or 30
	local R = (params.curlRadius or 0.36) * H
	local qCenter = (params.qCenter or 0.08) * H
	local yCenter = (params.yCenter or 0.63) * H
	local seed = params.seed or 1
	local uCount = params.uCount or 16
	local vCount = params.vCount or 30
	local tJoin = 0.48

	-- Base surface (unculled middle sheet) grid + normals.
	local baseGrid = {}
	local normalGrid = {}
	local function baseSurface(u, v)
		local w = u * 2 - 1
		local q, y = curlProfile(v, H, R, qCenter, yCenter)
		local wAbs = math.abs(w)
		local heightFactor = 1 - 0.40 * (wAbs ^ 1.55) + 0.05 * math.sin(w * 4.1 + seed * 1.7)
		local sweep = 0.9 * math.sin(w * 1.15 + seed * 0.6) * (0.25 + 0.75 * v) - 1.35 * w * w * v * 0.7
		local qOut = q + sweep
		local yOut = y * heightFactor - (1 - heightFactor) * 0.22 * H
		local widthTaper = 1 - 0.08 * math.sin(math.pi * v) + 0.05 * math.sin(w * 2.3 + seed)
		local x = (if w >= 0 then 1 else -1) * (wAbs ^ 0.94) * (W * 0.5) * widthTaper
		return Vector3.new(x, yOut, qOut)
	end
	for iv = 0, vCount do
		local row = {}
		for iu = 0, uCount do
			row[iu + 1] = baseSurface(iu / uCount, iv / vCount)
		end
		baseGrid[iv + 1] = row
	end
	for iv = 0, vCount do
		local row = {}
		for iu = 0, uCount do
			local pu0 = baseGrid[iv + 1][math.max(1, iu)]
			local pu1 = baseGrid[iv + 1][math.min(uCount + 1, iu + 2)]
			local pv0 = baseGrid[math.max(1, iv)][iu + 1]
			local pv1 = baseGrid[math.min(vCount + 1, iv + 2)][iu + 1]
			local du = pu1 - pu0
			local dv = pv1 - pv0
			local n = dv:Cross(du)
			if n.Magnitude < 1e-5 then
				n = Vector3.new(0, 1, 0)
			else
				n = n.Unit
				if n.Y < 0 and iv < vCount * 0.7 then
					n = -n
				end
			end
			row[iu + 1] = n
		end
		normalGrid[iv + 1] = row
	end

	local positions = {}
	local normals = {}
	local colors = {}
	local outerId = {}
	local innerId = {}

	local function addVertex(p, n, c)
		positions[#positions + 1] = p
		normals[#normals + 1] = n
		colors[#colors + 1] = c
		return #positions
	end

	for iv = 0, vCount do
		local v = iv / vCount
		local oRow = {}
		local iRow = {}
		for iu = 0, uCount do
			local u = iu / uCount
			local w = u * 2 - 1
			local baseP = baseGrid[iv + 1][iu + 1]
			local n = normalGrid[iv + 1][iu + 1]
			local thick = 0.22 + 0.70 * ((1 - v) ^ 0.85)
			local outerP = baseP + n * (thick * 0.5)
			local innerP = baseP - n * (thick * 0.5)
			local heightNorm = clamp01((baseP.Y + 2.8) / (H * 1.05 + 2.8))

			-- ---------------- OUTER (lit) surface colour ----------------
			local baseT
			if v < tJoin then
				baseT = 0.10 + 0.47 * (heightNorm ^ 1.15)
			else
				local lipU = (v - tJoin) / (1 - tJoin)
				baseT = 0.57 + 0.15 * smoothstep(0.0, 0.45, lipU) - 0.05 * smoothstep(0.82, 1.0, lipU)
			end
			local color = rampColor(palette, baseT)
			if v < tJoin then
				-- deep shadow base
				if heightNorm < 0.24 then
					color = color:Lerp(palette.AbyssNavy, (0.24 - heightNorm) / 0.24 * 0.55)
				end
				-- cel-shaded dark fold just under the crest
				local band = smoothstep(0.27, 0.34, heightNorm) * (1 - smoothstep(0.40, 0.48, heightNorm))
				color = color:Lerp(palette.DeepBlue, band * 0.50)
				-- bright lit upper face
				local lit = smoothstep(0.54, 0.66, heightNorm) * (1 - smoothstep(0.84, 0.96, heightNorm))
				color = color:Lerp(palette.SkyCyan, lit * 0.42)
				-- broken white-cyan painted highlight strokes across the upper face
				local win = smoothstep(0.38, 0.48, heightNorm) * (1 - smoothstep(0.74, 0.84, heightNorm))
				local stripes = math.sin(w * 6.5 + v * 9.0 + seed * 1.4) + 0.6 * math.sin(w * 2.7 - v * 4.0 + seed * 2.1)
				if win > 0.01 and stripes > 0.95 then
					local hi = clamp01((stripes - 0.95) * 2.4) * win
					color = color:Lerp(palette.FoamWhite, hi * 0.80)
					if hi > 0.55 then
						color = color:Lerp(palette.CausticWhite, (hi - 0.55) * 0.8)
					end
				end
			else
				local lipU = (v - tJoin) / (1 - tJoin)
				-- curved outer lip: cyan crescent then royal fold near underside
				color = color:Lerp(palette.SkyCyan, smoothstep(0.0, 0.35, lipU) * 0.26)
				local fold = smoothstep(0.22, 0.34, lipU) * (1 - smoothstep(0.48, 0.60, lipU))
				color = color:Lerp(palette.DeepBlue, fold * 0.44)
				-- bright outer ridge strokes
				local ridge = smoothstep(0.56, 0.64, v) * (1 - smoothstep(0.78, 0.88, v))
				local st = clamp01((math.sin(w * 5.2 + seed * 1.3) * 0.5 + 0.5 - 0.45) * 2.2)
				color = color:Lerp(palette.MintPale, ridge * st * 0.44)
				-- painterly white foam lip with jagged threshold
				local foamStart = 0.84 + 0.055 * math.sin(w * 8.5 + seed * 2.1)
					+ 0.03 * (hash01(math.floor((w + 1) * 60) + seed) - 0.5)
				local foam = smoothstep(foamStart, foamStart + 0.04, v)
				if foam > 0.004 then
					local ft = palette.FoamWhite:Lerp(palette.FoamCore, clamp01((v - foamStart) / 0.10))
					if hash01(iu * 31 + iv * 17 + seed) < 0.20 then
						ft = ft:Lerp(palette.MintPale, 0.30)
					end
					color = color:Lerp(ft, foam * 0.95)
				end
			end
			oRow[iu + 1] = addVertex(outerP, n, color)

			-- ---------------- INNER (shadow fold) surface colour ----------------
			local iT
			if v < tJoin then
				iT = 0.02 + 0.32 * (heightNorm ^ 1.25)
			else
				local lipU = (v - tJoin) / (1 - tJoin)
				iT = 0.08 + 0.30 * heightNorm + 0.20 * smoothstep(0.55, 0.95, lipU)
			end
			local icolor = rampColor(palette, iT)
			if v > 0.50 then
				local fold = smoothstep(0.50, 0.66, v) * (1 - smoothstep(0.80, 0.94, v))
				icolor = icolor:Lerp(palette.DeepBlue, fold * 0.42)
				local bounce = smoothstep(0.74, 0.88, v) * (1 - smoothstep(0.90, 1.0, v))
				local st = clamp01((math.sin(w * 3.8 + seed * 0.9) * 0.5 + 0.5 - 0.40) * 2.0)
				icolor = icolor:Lerp(palette.MintHalo, bounce * st * 0.42)
			end
			if v > 0.90 then
				local foam = smoothstep(0.90, 0.96, v)
				icolor = icolor:Lerp(palette.FoamWhite, foam * 0.60)
			end
			iRow[iu + 1] = addVertex(innerP, -n, icolor)
		end
		outerId[iv + 1] = oRow
		innerId[iv + 1] = iRow
	end

	local tris = {}
	local function addTri(a, b, c)
		tris[#tris + 1] = { a, b, c }
	end
	local function addQuad(a, b, c, d)
		addTri(a, b, c)
		addTri(a, c, d)
	end

	-- Outer and inner sheets (DoubleSided MeshPart handles winding visually;
	-- inner sheet occludes outer backfaces from inside the curl).
	for iv = 0, vCount - 1 do
		for iu = 0, uCount - 1 do
			addQuad(outerId[iv + 1][iu + 1], outerId[iv + 1][iu + 2], outerId[iv + 2][iu + 2], outerId[iv + 2][iu + 1])
			addQuad(innerId[iv + 1][iu + 1], innerId[iv + 2][iu + 1], innerId[iv + 2][iu + 2], innerId[iv + 1][iu + 2])
		end
	end

	-- Side walls (u=0 and u=1) + lip wall (v=1): visible thickness / rim.
	local function sideColor(v)
		local t = clamp01(v)
		local c = palette.DeepBlue:Lerp(palette.MidBlue, smoothstep(0.15, 0.55, t))
		c = c:Lerp(palette.SkyCyan, smoothstep(0.50, 0.74, t) * 0.55)
		if t > 0.84 then
			c = c:Lerp(palette.FoamWhite, smoothstep(0.84, 0.94, t) * 0.9)
		end
		return c
	end
	for iv = 0, vCount - 1 do
		local v0, v1 = iv / vCount, (iv + 1) / vCount
		for _, iu in ipairs({ 1, uCount + 1 }) do
			local o0, o1 = outerId[iv + 1][iu], outerId[iv + 2][iu]
			local i0, i1 = innerId[iv + 1][iu], innerId[iv + 2][iu]
			local pO0, pO1 = positions[o0], positions[o1]
			local pI0, pI1 = positions[i0], positions[i1]
			local n0 = (pO0 - baseGrid[iv + 1][iu]).Unit
			local n1 = (pO1 - baseGrid[iv + 2][iu]).Unit
			local c0 = sideColor(v0)
			local c1 = sideColor(v1)
			local a = addVertex(pO0, n0, c0)
			local b = addVertex(pI0, -n0, c0:Lerp(palette.DeepestNavy, 0.35))
			local c = addVertex(pI1, -n1, c1:Lerp(palette.DeepestNavy, 0.35))
			local d = addVertex(pO1, n1, c1)
			addQuad(a, b, c, d)
		end
	end
	do
		local iv = vCount
		for iu = 0, uCount - 1 do
			local o0, o1 = outerId[iv + 1][iu + 1], outerId[iv + 1][iu + 2]
			local i0, i1 = innerId[iv + 1][iu + 1], innerId[iv + 1][iu + 2]
			local pO0, pO1 = positions[o0], positions[o1]
			local pI0, pI1 = positions[i0], positions[i1]
			local c0 = palette.FoamWhite:Lerp(palette.FoamCore, 0.35)
			local c1 = palette.MintPale:Lerp(palette.FoamWhite, 0.5)
			local nLip = Vector3.new(0, -0.35, 1).Unit
			local a = addVertex(pO0, nLip, c0)
			local b = addVertex(pI0, nLip, c1)
			local c = addVertex(pI1, nLip, c1)
			local d = addVertex(pO1, nLip, c0)
			addQuad(a, b, c, d)
		end
	end

	-- Jagged foam teeth/spikes projecting from the lip (front/back triangles).
	local nTeeth = 18
	for k = 0, nTeeth - 1 do
		local uc = (k + 0.5) / nTeeth
		if hash01(k * 53 + seed * 7) > 0.18 then
			local src = baseSurface(uc, 1.0)
			local halfW = (W / nTeeth) * rngHalfWidth(hash01(k * 29 + seed))
			local len = 0.75 + 1.9 * hash01(k * 97 + seed * 3)
			local dir = Vector3.new((uc * 2 - 1) * 0.35, -0.65, 1.0).Unit
			local up = Vector3.new(0, 1, 0)
			local side = dir:Cross(up)
			if side.Magnitude < 1e-4 then
				side = Vector3.new(1, 0, 0)
			else
				side = side.Unit
			end
			local baseL = src - side * halfW
			local baseR = src + side * halfW
			local tip = src + dir * len
			local cTip = palette.FoamWhite:Lerp(palette.MintPale, 0.35)
			local cBase = palette.FoamCore:Lerp(palette.CausticWhite, 0.4)
			local n1 = dir
			local vL = addVertex(baseL, n1, cBase)
			local vR = addVertex(baseR, n1, cBase)
			local vT = addVertex(tip, n1, cTip)
			addTri(vL, vR, vT)
			-- back side with slightly darker tone so the spike reads solid
			local bL = addVertex(baseL, -n1, palette.MintPale:Lerp(palette.SkyCyan, 0.35))
			local bR = addVertex(baseR, -n1, palette.MintPale:Lerp(palette.SkyCyan, 0.35))
			local bT = addVertex(tip, -n1, palette.MintPale:Lerp(palette.SkyCyan, 0.2))
			addTri(bR, bL, bT)
		end
	end

	local mesh = AssetService:CreateEditableMesh()
	assert(mesh ~= nil, "OceanHeroVfx: CreateEditableMesh returned nil")
	local alphas = table.create(#positions, 1)
	local vertexIds = mesh:BatchAdd(Enum.MeshAttribute.Vertex, positions)
	local normalIds = mesh:BatchAdd(Enum.MeshAttribute.Normal, normals)
	local colorIds = mesh:BatchAdd(Enum.MeshAttribute.Color, colors, alphas)
	local faceLists = table.create(#tris)
	for f = 1, #tris do
		local t = tris[f]
		faceLists[f] = { vertexIds[t[1]], vertexIds[t[2]], vertexIds[t[3]] }
	end
	local faceIds = mesh:BatchAdd(Enum.MeshAttribute.Face, faceLists)
	local cornerNormals = table.create(#tris)
	local cornerColors = table.create(#tris)
	for f = 1, #tris do
		local t = tris[f]
		cornerNormals[f] = { normalIds[t[1]], normalIds[t[2]], normalIds[t[3]] }
		cornerColors[f] = { colorIds[t[1]], colorIds[t[2]], colorIds[t[3]] }
	end
	mesh:BatchSetFaceAttributes(faceIds, cornerNormals)
	mesh:BatchSetFaceAttributes(faceIds, cornerColors)

	return mesh, #tris, H, R, qCenter, yCenter
end

function OceanHeroVfx.new(OceanWaves, OceanConfig, options)
	options = options or {}
	local self = setmetatable({}, OceanHeroVfx)
	self.OceanWaves = OceanWaves
	self.Config = OceanConfig
	self.Palette = OceanConfig.Palette
	self.Folder = options.folder or Workspace
	self.WaveSet = options.waveSet
	self.Textures = options.textures or {}
	self.Heroes = {}
	self.Connections = {}
	self.Running = false
	self.EmitTimer = 0
	self.Specs = options.specs or {
		{ pos = Vector3.new(-26, 0, -15), yaw = 0.52, height = 10.0, width = 31, seed = 3, lipEmitter = 24 },
		{ pos = Vector3.new(30, 0, -36), yaw = -0.58, height = 8.5, width = 25, seed = 8, lipEmitter = 18 },
		{ pos = Vector3.new(-66, 0, -58), yaw = 0.30, height = 12.5, width = 38, seed = 13, lipEmitter = 14 },
	}
	return self
end

function OceanHeroVfx:_createEmitter(parent, localPos, name, textureId, isSparkle, rate)
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.Position = localPos
	attachment.Parent = parent
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = name .. "Emitter"
	emitter.Enabled = true
	emitter.Rate = rate
	emitter.Lifetime = NumberRange.new(0.75, 1.35)
	emitter.Speed = NumberRange.new(6, 15)
	emitter.SpreadAngle = Vector2.new(32, 26)
	emitter.Acceleration = Vector3.new(0, -24, 2)
	emitter.Drag = 0.35
	emitter.Rotation = NumberRange.new(-25, 25)
	emitter.RotSpeed = NumberRange.new(-90, 90)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, if isSparkle then 1.6 else 0.9),
		NumberSequenceKeypoint.new(0.35, if isSparkle then 2.2 else 1.7),
		NumberSequenceKeypoint.new(1, 0.25),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(0.6, 0.25),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	emitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(246, 249, 250)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(214, 224, 230)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(168, 186, 196)),
	})
	emitter.LightEmission = if isSparkle then 0.25 else 0.08
	emitter.LightInfluence = if isSparkle then 0.4 else 0.85
	emitter.ZOffset = 0.2
	emitter.Orientation = Enum.ParticleOrientation.FacingCamera
	emitter.Shape = Enum.ParticleEmitterShape.Sphere
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	emitter.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	if textureId ~= nil and textureId ~= "" then
		emitter.Texture = textureId
	end
	emitter.Parent = attachment
	return attachment, emitter
end

function OceanHeroVfx:start()
	if self.Running then
		return
	end
	self.Running = true
	local folder = Instance.new("Folder")
	folder.Name = "OceanHeroWaves"
	folder.Parent = self.Folder
	self.Folder2 = folder
	for i = 1, #self.Specs do
		local spec = self.Specs[i]
		local mesh, triCount, H, R, qCenter, yCenter = buildCurlMesh(self.Palette, {
			height = spec.height,
			width = spec.width,
			seed = spec.seed,
			uCount = 16,
			vCount = 30,
		})
		local meshPart = AssetService:CreateMeshPartAsync(Content.fromObject(mesh), {
			CollisionFidelity = Enum.CollisionFidelity.Default,
			RenderFidelity = Enum.RenderFidelity.Precise,
		})
		meshPart.Name = "HeroCurl_" .. tostring(i)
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
		meshPart.Parent = folder

		-- Lip spray emitter
		local phiLip = math.rad(-20)
		local lipLocal = Vector3.new(0, yCenter + R * math.sin(phiLip) + 0.4, qCenter + R * math.cos(phiLip))
		local _sprayAttach, sprayEmitter = self:_createEmitter(
			meshPart, lipLocal, "LipSpray", self.Textures.droplet, false, spec.lipEmitter or 18
		)
		-- Crest sparkle emitter
		local crestLocal = Vector3.new(0, H * 1.0 + 0.5, qCenter + R * 0.05)
		local _sparkAttach, sparkEmitter = self:_createEmitter(
			meshPart, crestLocal, "CrestSparkle", self.Textures.sparkle, true, 2.2
		)

		local hero = {
			spec = spec,
			mesh = mesh,
			meshPart = meshPart,
			triCount = triCount,
			height = H,
			radius = R,
			sprayEmitter = sprayEmitter,
			sparkEmitter = sparkEmitter,
			baseYaw = spec.yaw,
			phase = (i * 1.7) % (2 * math.pi),
		}
		self.Heroes[i] = hero
		-- initial placement
		self:_placeHero(hero, Workspace:GetServerTimeNow())
	end
end

function OceanHeroVfx:_placeHero(hero, time)
	local spec = hero.spec
	local h = 0
	if self.WaveSet ~= nil and self.OceanWaves ~= nil then
		local ok, height = pcall(function()
			return self.OceanWaves.getHeight(self.WaveSet, spec.pos.X, spec.pos.Z, time)
		end)
		if ok then
			h = height
		end
	end
	-- gentle independent bob/roll so heroes feel alive
	local bob = math.sin(time * 0.55 + hero.phase) * 0.35
	local roll = math.sin(time * 0.42 + hero.phase * 1.3) * math.rad(2.0)
	local yaw = hero.baseYaw + math.sin(time * 0.31 + hero.phase) * math.rad(2.2)
	hero.meshPart.CFrame = CFrame.new(spec.pos.X, h * 0.72 - 0.35 + bob, spec.pos.Z)
		* CFrame.Angles(0, yaw, roll)
end

function OceanHeroVfx:update(time, dt)
	if not self.Running then
		return
	end
	local cam = Workspace.CurrentCamera
	local camPos = if cam ~= nil then cam.CFrame.Position else Vector3.zero
	for i = 1, #self.Heroes do
		local hero = self.Heroes[i]
		self:_placeHero(hero, time)
		-- Distance cull emitters beyond 420 studs.
		if hero.spec ~= nil and hero.spec.pos ~= nil then
			local d = (hero.spec.pos - camPos).Magnitude
			local on = d < 420
			if hero.sprayEmitter ~= nil then hero.sprayEmitter.Enabled = on end
			if hero.sparkEmitter ~= nil then hero.sparkEmitter.Enabled = on end
		end
	end
end

function OceanHeroVfx:destroy()
	self.Running = false
	for i = 1, #self.Heroes do
		local hero = self.Heroes[i]
		if hero.meshPart ~= nil then
			hero.meshPart:Destroy()
		end
		if hero.mesh ~= nil then
			hero.mesh:Destroy()
		end
	end
	self.Heroes = {}
	if self.Folder2 ~= nil then
		self.Folder2:Destroy()
		self.Folder2 = nil
	end
end

return OceanHeroVfx
