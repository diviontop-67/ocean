--!nonstrict
--[[
StormFoamVfx - pooled world-space lacy foam quads attached to breaking crests
and windward rock impacts.

- Bounded pool (12 desktop / 7 mobile) of flat SurfaceGui quads using the
  seamless foam-lace texture (StormOcean_FoamLaceV4).
- Crest spawns: every scan samples a deterministic ring of Lagrangian surface
  points near the camera with OceanWaves.sampleSurface and picks breaking
  compression/steep-crest patches (foamSource / Jacobian).
- Rock spawns: windward waterline points of Config.RockFormations erupt with
  foam patches when a crest hits the rock.
- Each active foam patch stores its Lagrangian base (x,z), so it rides the
  actual orbital surface motion, aligns to the wave normal, stretches along
  the wind and fades over 4-6 seconds (persistent, then dissipates).
]]

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local StormFoamVfx = {}
StormFoamVfx.__index = StormFoamVfx

local GOLDEN = 0.6180339887498949
local TWO_PI = math.pi * 2
local PARK = CFrame.new(0, -500, 0)

local function clamp01(x)
	if x < 0 then return 0 elseif x > 1 then return 1 end
	return x
end

local function smooth01(x)
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end

local DEFAULTS = {
	texture = "rbxassetid://134499178161727", -- StormOcean_FoamLaceV4
	maxQuadsDesktop = 12,
	maxQuadsMobile = 7,
	scanInterval = 0.13,
	rockScanInterval = 0.55,
	windDirection = Vector3.new(-0.88, 0, 0.47),
}

function StormFoamVfx.new(OceanWaves, options)
	options = options or {}
	local self = setmetatable({}, StormFoamVfx)
	self.OceanWaves = OceanWaves
	self.WaveSet = options.waveSet
	self.Camera = options.camera
	self.Folder = options.folder or Workspace
	self.Texture = options.texture or DEFAULTS.texture
	self.Config = options.config
	self.RockFormations = self.Config and self.Config.RockFormations or {}
	self.WindDir = (options.windDirection or DEFAULTS.windDirection)
	local mag = math.sqrt(self.WindDir.X ^ 2 + self.WindDir.Z ^ 2)
	self.WindX = if mag > 1e-4 then self.WindDir.X / mag else -0.88
	self.WindZ = if mag > 1e-4 then self.WindDir.Z / mag else 0.47
	local isMobile = options.mobile
	if type(isMobile) ~= "boolean" then
		isMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	end
	self.MaxQuads = math.max(3, math.floor(options.maxQuads or (if isMobile then DEFAULTS.maxQuadsMobile else DEFAULTS.maxQuadsDesktop)))
	self.ScanInterval = DEFAULTS.scanInterval
	self.RockScanInterval = DEFAULTS.rockScanInterval
	self.Running = false
	self.Enabled = true
	self.ObstacleEnabled = true
	self.Underwater = false
	self.ScanAccum = 0
	self.RockAccum = 0
	self.ScanIndex = 0
	self.RockIndex = 0
	self.Rig = nil
	self.Slots = {}
	self.Conn = nil
	self.Scratch = OceanWaves.newSampleTable()
	self.TotalAmp = 20
	self.InvH = 1 / 11
	self:setWaveSet(options.waveSet)
	return self
end

function StormFoamVfx:setWaveSet(waveSet)
	self.WaveSet = waveSet
	if waveSet == nil then return end
	local amp = waveSet.totalAmplitude
	if type(amp) ~= "number" or amp <= 0 then
		local list = self.OceanWaves.listWaves(waveSet)
		amp = 0
		for i = 1, #list do
			if list[i].group ~= "rogue" then
				amp += list[i].amplitude
			end
		end
	end
	self.TotalAmp = math.max(amp, 1)
	self.InvH = 1 / (self.TotalAmp * 0.55)
end

function StormFoamVfx:_build()
	local rig = Instance.new("Folder")
	rig.Name = "StormFoamVfx"
	rig.Parent = self.Folder
	self.Rig = rig

	for i = 1, self.MaxQuads do
		local part = Instance.new("Part")
		part.Name = "FoamQuad" .. tostring(i)
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.new(10, 0.05, 7)
		part.CFrame = PARK
		part.Material = Enum.Material.SmoothPlastic
		part.Parent = rig

		local gui = Instance.new("SurfaceGui")
		gui.Name = "FoamGui"
		gui.Face = Enum.NormalId.Top
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 12
		gui.LightInfluence = 0
		gui.Brightness = 1
		gui.Enabled = false
		gui.Parent = part

		local img = Instance.new("ImageLabel")
		img.Name = "Lace"
		img.BackgroundTransparency = 1
		img.Size = UDim2.fromScale(1, 1)
		img.Image = self.Texture
		img.ImageColor3 = Color3.fromRGB(232, 238, 242)
		img.ImageTransparency = 1
		img.ScaleType = Enum.ScaleType.Stretch
		img.ResampleMode = Enum.ResamplerMode.Default
		img.Parent = gui

		self.Slots[i] = {
			part = part,
			gui = gui,
			img = img,
			active = false,
			age = 0,
			life = 1,
			baseX = 0,
			baseZ = 0,
			sizeX = 10,
			sizeZ = 7,
			opacity = 0.85,
			kind = "crest",
			seed = i * 1.37,
		}
	end
end

function StormFoamVfx:_spawn(baseX, baseZ, sizeX, sizeZ, life, opacity, kind)
	-- Prefer inactive slot, else recycle oldest.
	local best, bestAge = nil, -1
	for i = 1, #self.Slots do
		local s = self.Slots[i]
		if not s.active then
			best = s
			break
		end
		local frac = s.age / math.max(s.life, 0.01)
		if frac > bestAge then
			bestAge = frac
			best = s
		end
	end
	if best == nil then return false end
	best.active = true
	best.age = 0
	best.life = life
	best.baseX = baseX
	best.baseZ = baseZ
	best.sizeX = sizeX
	best.sizeZ = sizeZ
	best.opacity = opacity
	best.kind = kind
	best.gui.Enabled = true
	best.img.ImageTransparency = 1
	return true
end

function StormFoamVfx:_park(slot)
	slot.active = false
	slot.gui.Enabled = false
	slot.img.ImageTransparency = 1
	slot.part.CFrame = PARK
end

function StormFoamVfx:_nearActive(x, z, radius)
	local r2 = radius * radius
	for i = 1, #self.Slots do
		local s = self.Slots[i]
		if s.active and s.kind == "crest" then
			local dx = s.baseX - x
			local dz = s.baseZ - z
			if dx * dx + dz * dz < r2 then
				return true
			end
		end
	end
	return false
end

function StormFoamVfx:_scanCrests(t, camPos)
	if self.WaveSet == nil then return end
	local radii = { 20, 32, 46, 62, 82, 104 }
	local angles = 7
	self.ScanIndex += 1
	local scratch = self.Scratch
	local bestScore, bestX, bestZ, bestDist = -1, 0, 0, 0
	for r = 1, #radii do
		local radius = radii[r]
		for a = 0, angles - 1 do
			local ang = (a + self.ScanIndex * GOLDEN + r * 0.31) * (TWO_PI / angles)
			local x = camPos.X + math.cos(ang) * radius
			local z = camPos.Z + math.sin(ang) * radius
			self.OceanWaves.sampleSurface(self.WaveSet, x, z, t, scratch)
			local foam = scratch.foamSource or 0
			local jac = scratch.jacobian or 1
			local hNorm = scratch.y * self.InvH
			-- Require actual breaking/compression, not just a high crest.
			if foam > 0.06 or jac < 0.76 then
				local score = foam * 1.15 + clamp01((hNorm - 0.05) * 0.9) * 0.45 + clamp01((0.82 - jac) * 2.0) * 0.35
				if score > bestScore then
					bestScore = score
					bestX = x
					bestZ = z
					bestDist = radius
				end
			end
		end
	end
	if bestScore > 0.34 and not self:_nearActive(bestX, bestZ, 11) then
		local scale = 0.65 + 0.65 * clamp01(bestScore)
		local sizeX = (10 + bestDist * 0.085) * scale
		local sizeZ = sizeX * 0.66
		self:_spawn(bestX, bestZ, sizeX, sizeZ, 4.4 + 1.8 * clamp01(bestScore), 0.88, "crest")
	end
end

function StormFoamVfx:_scanRocks(t)
	if self.WaveSet == nil or not self.ObstacleEnabled then return end
	local list = self.RockFormations
	if list == nil or #list == 0 then return end
	self.RockIndex = self.RockIndex % #list + 1
	local f = list[self.RockIndex]
	if f.Spray == false and (f.FoamRadius or 0) <= 0 then return end
	local radius = f.Radius or 8
	local reach = f.FoamRadius or radius * 1.5
	-- Windward waterline point (incoming waves hit the upstream face).
	local x = f.X - self.WindX * radius * 0.78
	local z = f.Z - self.WindZ * radius * 0.78
	if self:_nearActive(x, z, math.max(6, radius * 0.55)) then return end
	local scratch = self.Scratch
	self.OceanWaves.sampleSurface(self.WaveSet, x, z, t, scratch)
	local foam = scratch.foamSource or 0
	local jac = scratch.jacobian or 1
	local hNorm = scratch.y * self.InvH
	local impact = clamp01((hNorm - 0.05) / 0.55) * 0.65 + clamp01((0.82 - jac) * 2.0) * 0.45 + foam * 0.6
	if impact > 0.34 or foam > 0.15 then
		local size = math.max(8, reach * 0.95) * (0.85 + 0.35 * clamp01(impact))
		self:_spawn(x, z, size, size * 0.62, 3.8 + 1.4 * clamp01(impact), 0.90, "rock")
	end
end

function StormFoamVfx:_updateSlots(dt, t, camPos)
	local scratch = self.Scratch
	local OceanWaves = self.OceanWaves
	local waveSet = self.WaveSet
	if waveSet == nil then return end
	for i = 1, #self.Slots do
		local s = self.Slots[i]
		if s.active then
			s.age += dt
			if s.age >= s.life then
				self:_park(s)
			else
				local progress = s.age / s.life
				OceanWaves.sampleSurface(waveSet, s.baseX, s.baseZ, t, scratch)
				local n = scratch.normal
				if n.Y < 0.2 then
					-- Steep face: keep patch attached but project upward.
					n = Vector3.new(n.X, 0.2, n.Z).Unit
				end
				-- Wind tangent projected onto the local surface plane.
				local nx, ny, nz = n.X, n.Y, n.Z
				local wx, wz = self.WindX, self.WindZ
				local dot = nx * wx + nz * wz
				local tx, ty, tz = wx - nx * dot, -ny * dot, wz - nz * dot
				local tl = math.sqrt(tx * tx + ty * ty + tz * tz)
				if tl < 1e-4 then
					tx, ty, tz = 1, 0, 0
				else
					tx, ty, tz = tx / tl, ty / tl, tz / tl
				end
				local right = Vector3.new(tx, ty, tz)
				local up = Vector3.new(nx, ny, nz)
				local back = right:Cross(up)
				if back.Magnitude < 1e-4 then
					back = Vector3.new(0, 0, 1)
				else
					back = back.Unit
				end
				local grow = smooth01(progress / 0.35)
				local scale = 0.72 + 0.48 * grow
				local pos = Vector3.new(scratch.x, scratch.y + 0.34, scratch.z)
				-- Center the patch slightly downwind as it stretches.
				pos += right * (s.sizeX * (0.12 + 0.18 * progress))
				s.part.Size = Vector3.new(s.sizeX * scale, 0.05, s.sizeZ * scale)
				s.part.CFrame = CFrame.fromMatrix(pos, right, up, back)
				local fadeIn = smooth01(progress / 0.10)
				local fadeOut = smooth01((1.0 - progress) / 0.42)
				local alpha = s.opacity * fadeIn * fadeOut
				-- Break up with a gentle global oscillation so patch edges breathe.
				local breathe = 0.88 + 0.12 * math.sin(t * 2.1 + s.seed * 5.3)
				s.img.ImageTransparency = 1 - clamp01(alpha * breathe)
			end
		end
	end
end

function StormFoamVfx:update(dt, waveSet, camera)
	if not self.Running then return end
	if waveSet ~= nil and waveSet ~= self.WaveSet then
		self:setWaveSet(waveSet)
	end
	if not self.Enabled or self.Underwater or self.WaveSet == nil then
		if not self.Underwater and not self.Enabled then
			for i = 1, #self.Slots do
				if self.Slots[i].active then self:_park(self.Slots[i]) end
			end
		end
		return
	end
	local cam = camera or self.Camera or Workspace.CurrentCamera
	if cam == nil then return end
	local camPos = cam.CFrame.Position
	local t = Workspace:GetServerTimeNow()
	self.ScanAccum += dt
	if self.ScanAccum >= self.ScanInterval then
		self.ScanAccum = 0
		self:_scanCrests(t, camPos)
	end
	self.RockAccum += dt
	if self.RockAccum >= self.RockScanInterval then
		self.RockAccum = 0
		self:_scanRocks(t)
	end
	self:_updateSlots(dt, t, camPos)
end

function StormFoamVfx:setUnderwater(isUnder)
	self.Underwater = isUnder == true
	if self.Underwater then
		for i = 1, #self.Slots do
			if self.Slots[i].active then self:_park(self.Slots[i]) end
		end
	end
end

function StormFoamVfx:setEnabled(enabled)
	self.Enabled = enabled == true
	if not self.Enabled then
		for i = 1, #self.Slots do
			if self.Slots[i].active then self:_park(self.Slots[i]) end
		end
	end
end

function StormFoamVfx:setObstacleEnabled(enabled)
	self.ObstacleEnabled = enabled == true
	if not self.ObstacleEnabled then
		for i = 1, #self.Slots do
			local s = self.Slots[i]
			if s.active and s.kind == "rock" then
				self:_park(s)
			end
		end
	end
end

function StormFoamVfx:start()
	if self.Running then return self end
	self.Running = true
	if self.Rig == nil then
		self:_build()
	end
	if self._auto then
		self.Conn = RunService.RenderStepped:Connect(function(dt)
			self:update(dt)
		end)
	end
	return self
end

function StormFoamVfx:destroy()
	self.Running = false
	if self.Conn ~= nil then
		self.Conn:Disconnect()
		self.Conn = nil
	end
	if self.Rig ~= nil then
		self.Rig:Destroy()
		self.Rig = nil
	end
	self.Slots = {}
end

return StormFoamVfx
