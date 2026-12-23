--!nonstrict
--[[
	UnderwaterVisibilityController
	Depth-based local ambient visuals for the underwater world. Owns ONLY
	camera-local suspended silt / plankton particles, gentle light shafts and
	soft caustic bands. It never creates a ColorCorrectionEffect, ScreenGui or
	bubble overlay - StormOceanClient owns the single underwater tint/bubble
	state and publishes Workspace.OceanCameraUnderwater / OceanCameraDepth.

	API:
	  UnderwaterVisibilityController.computeDepthVisibility(depth, opts?) -> 0..1 (pure)
	  UnderwaterVisibilityController.new(opts?) -> controller
	    opts = { workspace?, camera?, reducedMotion?, maxParticles?, quality?, enabled? }
	  controller:setEnabled(enabled: boolean)
	  controller:update(dt?)
	  controller:destroy()
	  controller:getState()
	  controller:setReducedMotion(enabled: boolean)

	All effects are pooled and bounded (2 particle emitters + fixed shaft/caustic
	pool). Reduced-motion disables particles and shafts/caustics but still
	publishes the depth visibility factor. destroy() cleans every instance.
]]

local UnderwaterVisibilityController = {}
UnderwaterVisibilityController.__index = UnderwaterVisibilityController

UnderwaterVisibilityController.Version = 1

local function clamp(value, minValue, maxValue)
	if value < minValue then
		return minValue
	elseif value > maxValue then
		return maxValue
	end
	return value
end

local function smooth01(t)
	t = clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Pure depth visibility factor: 1 at the surface, decaying smoothly to
-- minFactor in the abyss. Above the waterline returns 0.
-- opts = { maxDepth = 110, minFactor = 0.18, power = 1.35 }
function UnderwaterVisibilityController.computeDepthVisibility(depth, opts)
	if type(depth) ~= "number" or depth ~= depth then
		return 0
	end
	if depth < 0 then
		return 0
	end
	opts = opts or {}
	local maxDepth = tonumber(opts.maxDepth) or 110
	if maxDepth <= 0 then
		maxDepth = 110
	end
	local minFactor = clamp(tonumber(opts.minFactor) or 0.18, 0, 1)
	local power = tonumber(opts.power) or 1.35
	if power <= 0 then
		power = 1.35
	end
	local t = clamp(depth / maxDepth, 0, 1)
	local fade = math.pow(1 - smooth01(t), power)
	return clamp(minFactor + (1 - minFactor) * fade, 0, 1)
end

-- Pure ambient state from workspace attributes/camera depth. Useful for tests
-- and for other ambient writers.
function UnderwaterVisibilityController.resolveDepthState(underwaterAttr, depthAttr, cameraY, waterY)
	local water = tonumber(waterY) or 0
	local depth
	if type(depthAttr) == "number" and depthAttr == depthAttr then
		depth = depthAttr
	elseif type(cameraY) == "number" and cameraY == cameraY then
		depth = water - cameraY
	else
		depth = 0
	end
	local underwater
	if type(underwaterAttr) == "boolean" then
		underwater = underwaterAttr
	else
		underwater = depth > 0.25
	end
	if not underwater then
		depth = math.min(depth, 0)
	end
	return underwater, math.max(depth, 0)
end

local function getAttr(inst, name)
	if inst ~= nil and inst.GetAttribute ~= nil then
		local ok, value = pcall(function()
			return inst:GetAttribute(name)
		end)
		if ok then
			return value
		end
	end
	return nil
end

local function setAttr(inst, name, value)
	if inst ~= nil and inst.SetAttribute ~= nil then
		pcall(function()
			inst:SetAttribute(name, value)
		end)
	end
end

local function destroyInstance(inst)
	if inst ~= nil then
		pcall(function()
			inst:Destroy()
		end)
	end
end

function UnderwaterVisibilityController.new(opts)
	opts = opts or {}
	local self = setmetatable({}, UnderwaterVisibilityController)
	self.enabled = opts.enabled ~= false
	self.workspace = opts.workspace
	if self.workspace == nil and game ~= nil and game.GetService ~= nil then
		local ok, ws = pcall(function()
			return game:GetService("Workspace")
		end)
		if ok then
			self.workspace = ws
		end
	end
	self.camera = opts.camera
	self.reducedMotion = opts.reducedMotion == true
	self._explicitReducedMotion = opts.reducedMotion == true
	self.quality = opts.quality or "desktop"
	if self.quality ~= "mobile" and self.quality ~= "desktop" then
		self.quality = "desktop"
	end
	self.maxParticles = tonumber(opts.maxParticles) or (if self.quality == "mobile" then 64 else 120)
	self.maxParticles = clamp(self.maxParticles, 4, 240)
	self.time = 0
	self.depth = 0
	self.factor = 0
	self.underwater = false
	self.destroyed = false
	self._built = false
	self._folder = nil
	self._cameraAttachment = nil
	self._silt = nil
	self._plankton = nil
	self._shafts = {}
	self._caustics = {}
	self._connections = {}
	self._waterSampler = false -- false = not resolved, nil = unavailable
	return self
end

function UnderwaterVisibilityController:_resolveWaterSampler()
	if self._waterSampler ~= false then
		return self._waterSampler
	end
	local ok, sampler = pcall(function()
		if script ~= nil and script.Parent ~= nil then
			return require(script.Parent:WaitForChild("WaterSurfaceSampler", 0))
		end
		return require("../shared/WaterSurfaceSampler")
	end)
	if ok and type(sampler) == "table" then
		self._waterSampler = sampler
	else
		self._waterSampler = nil
	end
	return self._waterSampler
end

function UnderwaterVisibilityController:_resolveCamera()
	local cam = self.camera
	if self.workspace ~= nil then
		local ok, current = pcall(function()
			return self.workspace.CurrentCamera
		end)
		if ok and current ~= nil then
			cam = current
		end
	end
	self.camera = cam
	return cam
end

function UnderwaterVisibilityController:_getWaterY()
	local sampler = self:_resolveWaterSampler()
	if sampler ~= nil and type(sampler.getMeanWaterLevel) == "function" then
		local ok, y = pcall(sampler.getMeanWaterLevel)
		if ok and type(y) == "number" then
			return y
		end
	end
	return 0
end

local function makeParticleEmitter(parent, name, color, rateBase, lifetimeMin, lifetimeMax, sizeMin, sizeMax)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = name
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Color = color
	emitter.LightEmission = 0.05
	emitter.LightInfluence = 0.2
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, sizeMin),
		NumberSequenceKeypoint.new(1, sizeMax),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.86),
		NumberSequenceKeypoint.new(0.25, 0.7),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(lifetimeMin, lifetimeMax)
	emitter.Rate = 0
	emitter.Speed = NumberRange.new(-0.35, 0.35)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0.02, 0.015, 0)
	emitter.Drag = 0.35
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-14, 14)
	emitter.Orientation = Enum.ParticleOrientation.FacingCamera
	emitter.ZOffset = 0.25
	emitter.Enabled = false
	emitter.Parent = parent
	emitter:SetAttribute("BaseRate", rateBase)
	return emitter
end

function UnderwaterVisibilityController:_build()
	if self._built or self.destroyed then
		return
	end
	local ws = self.workspace
	if ws == nil or Instance == nil then
		return
	end
	local okBuild, err = pcall(function()
		local folder = Instance.new("Folder")
		folder.Name = "UnderwaterVisibility"
		folder.Parent = ws
		self._folder = folder

		local shaftCount = if self.quality == "mobile" then 2 else 4
		for i = 1, shaftCount do
			local shaft = Instance.new("Part")
			shaft.Name = "UnderwaterLightShaft_" .. tostring(i)
			shaft.Anchored = true
			shaft.CanCollide = false
			shaft.CanTouch = false
			shaft.CanQuery = false
			shaft.CastShadow = false
			shaft.Massless = true
			shaft.Material = Enum.Material.Neon
			shaft.Color = Color3.fromRGB(150, 208, 198)
			shaft.Transparency = 1
			shaft.Size = Vector3.new(2.6 + (i % 2) * 1.4, 24 + (i % 3) * 5, 0.16)
			shaft.Parent = folder
			table.insert(self._shafts, shaft)
		end

		local causticCount = if self.quality == "mobile" then 2 else 3
		for i = 1, causticCount do
			local band = Instance.new("Part")
			band.Name = "UnderwaterCausticBand_" .. tostring(i)
			band.Anchored = true
			band.CanCollide = false
			band.CanTouch = false
			band.CanQuery = false
			band.CastShadow = false
			band.Massless = true
			band.Material = Enum.Material.Neon
			band.Color = Color3.fromRGB(128, 190, 184)
			band.Transparency = 1
			band.Size = Vector3.new(13 + (i % 2) * 5, 0.06, 7 + (i % 2) * 3)
			band.Parent = folder
			table.insert(self._caustics, band)
		end

		self._built = true
	end)
	if not okBuild then
		-- Bounded visuals are optional; never break the client if instances fail.
		self._built = false
		self._lastBuildError = tostring(err)
	end
end

function UnderwaterVisibilityController:_ensureEmitters(camera)
	if camera == nil or self.destroyed then
		return
	end
	if self._cameraAttachment ~= nil then
		if self._cameraAttachment.Parent ~= camera then
			pcall(function()
				self._cameraAttachment.Parent = camera
			end)
		end
		return
	end
	local ok = pcall(function()
		local attachment = Instance.new("Attachment")
		attachment.Name = "UnderwaterCameraEmitter"
		attachment.Parent = camera
		self._cameraAttachment = attachment
		local lifetime = 8.0
		local budgetRate = self.maxParticles / lifetime
		self._silt = makeParticleEmitter(
			attachment,
			"SuspendedSilt",
			Color3.fromRGB(176, 198, 190),
			budgetRate * 0.62,
			6.0,
			11.0,
			0.12,
			0.55
		)
		self._plankton = makeParticleEmitter(
			attachment,
			"Plankton",
			Color3.fromRGB(150, 208, 186),
			budgetRate * 0.32,
			4.0,
			8.0,
			0.08,
			0.28
		)
	end)
	if not ok then
		self._cameraAttachment = nil
		self._silt = nil
		self._plankton = nil
	end
end

function UnderwaterVisibilityController:_hideAll()
	if self._silt ~= nil then
		self._silt.Enabled = false
		self._silt.Rate = 0
	end
	if self._plankton ~= nil then
		self._plankton.Enabled = false
		self._plankton.Rate = 0
	end
	for _, shaft in ipairs(self._shafts) do
		shaft.Transparency = 1
	end
	for _, band in ipairs(self._caustics) do
		band.Transparency = 1
	end
end

function UnderwaterVisibilityController:_publish()
	local folder = self._folder
	if folder == nil then
		return
	end
	setAttr(folder, "VisibilityEnabled", self.enabled)
	setAttr(folder, "VisibilityUnderwater", self.underwater)
	setAttr(folder, "VisibilityDepth", self.depth)
	setAttr(folder, "VisibilityDepthFactor", self.factor)
	setAttr(folder, "VisibilityReducedMotion", self.reducedMotion)
	setAttr(folder, "VisibilityQuality", self.quality)
	setAttr(folder, "VisibilityParticleBudget", self.maxParticles)
	setAttr(folder, "VisibilityParticleCount", if self._silt ~= nil and self._silt.Enabled then 2 else 0)
	setAttr(folder, "VisibilityShaftCount", #self._shafts)
	setAttr(folder, "VisibilityTime", self.time)
	if self.workspace ~= nil and self.workspace ~= folder then
		setAttr(self.workspace, "UnderwaterVisibilityFactor", self.factor)
		setAttr(self.workspace, "UnderwaterVisibilityActive", self.enabled and self.underwater)
		setAttr(self.workspace, "UnderwaterVisibilityDepth", self.depth)
	end
end

function UnderwaterVisibilityController:setEnabled(enabled)
	self.enabled = enabled ~= false
	if not self.enabled then
		self:_hideAll()
		self.factor = 0
		self:_publish()
	end
	return self
end

function UnderwaterVisibilityController:setReducedMotion(reduced)
	self._explicitReducedMotion = reduced == true
	self.reducedMotion = self._explicitReducedMotion
	if self.reducedMotion then
		if self._silt ~= nil then
			self._silt.Enabled = false
			self._silt.Rate = 0
		end
		if self._plankton ~= nil then
			self._plankton.Enabled = false
			self._plankton.Rate = 0
		end
		for _, shaft in ipairs(self._shafts) do
			shaft.Transparency = 1
		end
		for _, band in ipairs(self._caustics) do
			band.Transparency = 1
		end
	end
	self:_publish()
	return self
end

function UnderwaterVisibilityController:update(dt)
	if self.destroyed then
		return self
	end
	local step = tonumber(dt) or (1 / 30)
	step = clamp(step, 0, 0.1)
	self.time += step

	local ws = self.workspace
	if ws == nil then
		return self
	end

	-- Reduced motion can also be broadcast on the workspace.
	local wsReduced = getAttr(ws, "ReducedMotionEnabled") == true or getAttr(ws, "ReducedMotion") == true
	self.reducedMotion = self._explicitReducedMotion == true or wsReduced

	if not self.enabled then
		self:_hideAll()
		self.factor = 0
		self.underwater = false
		self:_publish()
		return self
	end

	local camera = self:_resolveCamera()
	local underwaterAttr = getAttr(ws, "OceanCameraUnderwater")
	local depthAttr = getAttr(ws, "OceanCameraDepth")
	local cameraY = nil
	if camera ~= nil then
		local ok, pos = pcall(function()
			return camera.CFrame.Position
		end)
		if ok and pos ~= nil then
			cameraY = pos.Y
		end
	end
	local waterY = self:_getWaterY()
	local underwater, depth = UnderwaterVisibilityController.resolveDepthState(underwaterAttr, depthAttr, cameraY, waterY)
	self.underwater = underwater and depth >= 0.25
	self.depth = depth
	self.factor = if self.underwater then UnderwaterVisibilityController.computeDepthVisibility(depth) else 0

	self:_build()
	if not self._built then
		return self
	end
	self:_ensureEmitters(camera)
	local active = self.enabled and self.underwater and self.factor > 0
	local reduced = self.reducedMotion

	-- Pooled particles: bounded by maxParticles / lifetime budget.
	if self._silt ~= nil and self._plankton ~= nil then
		if active and not reduced then
			local lifetime = 8.0
			local totalRate = (self.maxParticles / lifetime) * self.factor
			self._silt.Rate = clamp(totalRate * 0.62, 0, 60)
			self._plankton.Rate = clamp(totalRate * 0.32, 0, 60)
			self._silt.Enabled = self._silt.Rate > 0.01
			self._plankton.Enabled = self._plankton.Rate > 0.01
		else
			self._silt.Enabled = false
			self._silt.Rate = 0
			self._plankton.Enabled = false
			self._plankton.Rate = 0
		end
	end

	-- Camera-local light shafts and caustic bands (world parts, never UI).
	if camera ~= nil then
		local okCF, camCF = pcall(function()
			return camera.CFrame
		end)
		if okCF and camCF ~= nil then
			local t = self.time
			local showShafts = active and not reduced
			for i, shaft in ipairs(self._shafts) do
				if showShafts then
					local phase = i * 1.73
					local x = -10 + (i - 1) * (20 / math.max(1, #self._shafts)) + math.sin(t * 0.11 + phase) * 2.0
					local y = 2.0 + math.cos(t * 0.07 + phase * 0.7) * 1.6
					local z = -(15 + (i % 2) * 5)
					local tilt = 0.22 + math.sin(t * 0.06 + phase) * 0.05
					local cf = camCF * CFrame.new(x, y, z) * CFrame.Angles(0, 0, tilt)
					shaft.CFrame = cf
					shaft.Transparency = 1 - (0.02 + 0.075 * self.factor)
				else
					shaft.Transparency = 1
				end
			end
			local showCaustics = active and not reduced and self.factor > 0.12
			for i, band in ipairs(self._caustics) do
				if showCaustics then
					local phase = i * 2.11
					local x = math.sin(t * 0.09 + phase) * 4.5
					local y = 3.2 + math.sin(t * 0.13 + phase) * 0.35
					local z = -(11 + (i % 2) * 4)
					local yaw = math.sin(t * 0.05 + phase) * 0.18
					band.CFrame = camCF * CFrame.new(x, y, z)
						* CFrame.Angles(math.rad(82), yaw, 0)
					band.Transparency = 1 - (0.018 + 0.05 * self.factor)
				else
					band.Transparency = 1
				end
			end
		end
	end

	self:_publish()
	return self
end

function UnderwaterVisibilityController:getState()
	return {
		Enabled = self.enabled,
		Underwater = self.underwater,
		Depth = self.depth,
		DepthFactor = self.factor,
		ReducedMotion = self.reducedMotion,
		Quality = self.quality,
		ParticleBudget = self.maxParticles,
		ParticleCount = if self._silt ~= nil and self._silt.Enabled then 2 else 0,
		ShaftCount = #self._shafts,
		CausticCount = #self._caustics,
		Time = self.time,
	}
end

function UnderwaterVisibilityController:destroy()
	if self.destroyed then
		return
	end
	self.destroyed = true
	for _, connection in ipairs(self._connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	self._connections = {}
	destroyInstance(self._cameraAttachment)
	self._cameraAttachment = nil
	self._silt = nil
	self._plankton = nil
	self._shafts = {}
	self._caustics = {}
	destroyInstance(self._folder)
	self._folder = nil
	if self.workspace ~= nil then
		setAttr(self.workspace, "UnderwaterVisibilityActive", false)
		setAttr(self.workspace, "UnderwaterVisibilityFactor", 0)
	end
	self._built = false
end

return UnderwaterVisibilityController
