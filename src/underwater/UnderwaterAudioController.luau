--!nonstrict
--[[
	UnderwaterAudioController
	Thin helper that drives the EXISTING StormAudio environment (underwater /
	cave muffling) and optionally a single spatial ambient layer. It never
	creates global wind/ocean beds, never creates an AudioListener and never
	uploads/requires new asset IDs.

	API:
	  UnderwaterAudioController.computeMix(state, opts?) -> {underwater, indoorFactor, rainExposure, intensity} (pure)
	  UnderwaterAudioController.applyToStormAudio(stormAudio, env) -> boolean (guarded)
	  UnderwaterAudioController.new(opts?) -> controller
	    opts = { stormAudio?, foley?, workspace?, camera?, enabled?, spatialLayers?,
	             anchor?, spatialAssetId?, assets?, qaParent?, driveFoley? }
	  controller:setEnabled(enabled)
	  controller:setStormAudio(stormAudio)
	  controller:setFoley(foley)
	  controller:setZone(zoneId?)
	  controller:setUnderwater(underwater?, depth?)   -- manual override (nil clears)
	  controller:update(dt?)
	  controller:applyEnvironment(env)                -- forward explicit env to StormAudio
	  controller:getState()
	  controller:destroy()

	State is read from Workspace attrs owned by StormOceanClient:
	  OceanCameraUnderwater (boolean), OceanCameraDepth (number),
	  StormIndoorFactor (number, optional) plus the live camera fallback.
]]

local UnderwaterConfig
do
	local ok, mod = pcall(function()
		if script ~= nil and script.Parent ~= nil then
			return require(script.Parent:WaitForChild("UnderwaterConfig", 2))
		end
		return require("./UnderwaterConfig")
	end)
	if ok and type(mod) == "table" then
		UnderwaterConfig = mod
	else
		local ok2, mod2 = pcall(require, "./UnderwaterConfig")
		UnderwaterConfig = if ok2 then mod2 else nil
	end
end

local UnderwaterAudioController = {}
UnderwaterAudioController.__index = UnderwaterAudioController

UnderwaterAudioController.Version = 1

-- Existing uploaded asset ID (StormAudioAssetOverrides.storm_rumble). Reused
-- only for the optional spatial deep layer; no new asset is required.
UnderwaterAudioController.DefaultSpatialAssetId = "rbxassetid://89016035840223"

local function clamp(value, minValue, maxValue)
	if value < minValue then
		return minValue
	elseif value > maxValue then
		return maxValue
	end
	return value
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

-- Pure environment mix for StormAudio:setEnvironment.
function UnderwaterAudioController.computeMix(state, opts)
	state = state or {}
	opts = opts or {}
	local underwater = state.underwater == true
	local depth = clamp(tonumber(state.depth) or 0, 0, 250)
	local indoor = clamp(tonumber(state.indoorFactor) or 0, 0, 1)
	local baseIntensity = clamp(tonumber(state.intensity) or 1, 0, 2)
	local depthMuffle = if underwater then clamp(depth / 80, 0, 1) else 0
	local minIndoor = tonumber(opts.minUnderwaterIndoor) or 0.45
	local depthIndoor = if underwater then minIndoor + (1 - minIndoor) * depthMuffle else 0
	local indoorFactor = clamp(math.max(indoor, depthIndoor), 0, 1)
	local rainExposure = if underwater then 0 else clamp(1 - indoor, 0, 1)
	local intensity = baseIntensity * (if underwater then 1 - 0.35 * depthMuffle else 1 - 0.25 * indoor)
	return {
		underwater = underwater,
		indoorFactor = indoorFactor,
		rainExposure = rainExposure,
		intensity = clamp(intensity, 0, 2),
		-- extra context for callers (not required by StormAudio)
		depth = depth,
		depthMuffle = depthMuffle,
	}
end

function UnderwaterAudioController.applyToStormAudio(stormAudio, env)
	if stormAudio == nil or type(stormAudio.setEnvironment) ~= "function" then
		return false
	end
	local ok, result = pcall(function()
		stormAudio:setEnvironment({
			underwater = env.underwater == true,
			indoorFactor = env.indoorFactor,
			rainExposure = env.rainExposure,
			intensity = env.intensity,
		})
	end)
	if ok then
		return result ~= false
	end
	return false
end

local function applyToFoley(foley, indoors, zone)
	if foley == nil or type(foley.setEnvironment) ~= "function" then
		return false
	end
	local ok, result = pcall(function()
		foley:setEnvironment(indoors, zone)
	end)
	return ok and result ~= false
end

function UnderwaterAudioController.new(opts)
	opts = opts or {}
	local self = setmetatable({}, UnderwaterAudioController)
	self.enabled = opts.enabled ~= false
	self.stormAudio = opts.stormAudio
	self.foley = opts.foley
	self.driveFoley = opts.driveFoley ~= false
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
	self.quality = opts.quality or "desktop"
	self.zoneId = opts.zoneId
	self.spatialLayers = opts.spatialLayers == true
	self.spatialAssetId = opts.spatialAssetId
		or (type(opts.assets) == "table" and (opts.assets.deep_ambient or opts.assets.underwater_ambient or opts.assets.storm_rumble))
		or UnderwaterAudioController.DefaultSpatialAssetId
	self.anchor = opts.anchor
	self.qaParent = opts.qaParent
	self._manualUnderwater = nil
	self._manualDepth = nil
	self._spatialSound = nil
	self._spatialAnchor = nil
	self._spatialPlaying = false
	self._lastStormSig = nil
	self._lastPublishSig = nil
	self._lastFoleyIndoors = nil
	self._lastFoleyZone = nil
	self._env = {
		underwater = false,
		indoorFactor = 0,
		rainExposure = 1,
		intensity = 1,
		depth = 0,
		depthMuffle = 0,
	}
	self._underwater = false
	self._depth = 0
	self._zone = nil
	self._destroyed = false
	self._updates = 0
	return self
end

function UnderwaterAudioController:setEnabled(enabled)
	self.enabled = enabled ~= false
	if not self.enabled then
		-- Let the environment return to surface/open without destroying refs.
		local surface = {
			underwater = false,
			indoorFactor = 0,
			rainExposure = 1,
			intensity = 1,
		}
		UnderwaterAudioController.applyToStormAudio(self.stormAudio, surface)
		if self.driveFoley then
			applyToFoley(self.foley, false, nil)
		end
		self:_updateSpatial(0, false)
		self._lastStormSig = nil
		self:_publish()
	end
	return self
end

function UnderwaterAudioController:setStormAudio(stormAudio)
	self.stormAudio = stormAudio
	self._lastStormSig = nil
	return self
end

function UnderwaterAudioController:setFoley(foley)
	self.foley = foley
	self._lastFoleyIndoors = nil
	self._lastFoleyZone = nil
	return self
end

function UnderwaterAudioController:setZone(zoneId)
	self.zoneId = zoneId
	return self
end

-- nil clears the manual override and returns to Workspace attrs.
function UnderwaterAudioController:setUnderwater(underwater, depth)
	if underwater == nil then
		self._manualUnderwater = nil
		self._manualDepth = nil
	else
		self._manualUnderwater = underwater == true
		if type(depth) == "number" and depth == depth then
			self._manualDepth = math.max(depth, 0)
		else
			self._manualDepth = nil
		end
	end
	return self
end

function UnderwaterAudioController:_resolveCamera()
	if self.workspace ~= nil then
		local ok, current = pcall(function()
			return self.workspace.CurrentCamera
		end)
		if ok and current ~= nil then
			self.camera = current
		end
	end
	return self.camera
end

function UnderwaterAudioController:_resolveAnchor()
	if self._spatialAnchor ~= nil then
		return self._spatialAnchor
	end
	if self.anchor ~= nil then
		self._spatialAnchor = self.anchor
		return self.anchor
	end
	local ws = self.workspace
	if ws ~= nil and ws.FindFirstChild ~= nil then
		local ok, found = pcall(function()
			local habitats = ws:FindFirstChild("UnderwaterHabitats")
			if habitats ~= nil then
				local zone = habitats:FindFirstChild("Zone_DeepWreck")
				if zone ~= nil then
					return zone:FindFirstChildWhichIsA("BasePart", true)
				end
			end
			return nil
		end)
		if ok and found ~= nil then
			self._spatialAnchor = found
			return found
		end
	end
	return nil
end

function UnderwaterAudioController:_ensureSpatial()
	if not self.spatialLayers or self._spatialSound ~= nil or self._destroyed then
		return
	end
	local anchor = self:_resolveAnchor()
	if anchor == nil or Instance == nil or type(self.spatialAssetId) ~= "string" or self.spatialAssetId == "" then
		return
	end
	local ok = pcall(function()
		local sound = Instance.new("Sound")
		sound.Name = "UnderwaterDeepAmbient"
		sound.SoundId = self.spatialAssetId
		sound.Looped = true
		sound.Volume = 0
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = 18
		sound.RollOffMaxDistance = 180
		sound.PlaybackSpeed = 0.78
		sound.Parent = anchor
		if sound.SetAttribute ~= nil then
			sound:SetAttribute("SpatialUnderwaterLayer", true)
		end
		self._spatialSound = sound
	end)
	if not ok then
		self._spatialSound = nil
	end
end

function UnderwaterAudioController:_updateSpatial(dt, active)
	self:_ensureSpatial()
	local sound = self._spatialSound
	if sound == nil then
		return
	end
	local targetVolume = if active then 0.16 + 0.22 * clamp((tonumber(self._depth) or 0) / 90, 0, 1) else 0
	local ok = pcall(function()
		local alpha = clamp((tonumber(dt) or 0.033) * 2.2, 0, 1)
		sound.Volume = sound.Volume + (targetVolume - sound.Volume) * alpha
		if active and not self._spatialPlaying then
			self._spatialPlaying = true
			sound:Play()
		elseif not active and self._spatialPlaying and sound.Volume < 0.02 then
			self._spatialPlaying = false
			sound:Stop()
		end
	end)
	if not ok then
		-- Graceful if the anchor is destroyed or audio is unavailable.
		if sound ~= nil and sound.Parent == nil then
			self._spatialSound = nil
			self._spatialAnchor = nil
			self._spatialPlaying = false
		end
	end
end

function UnderwaterAudioController:_publish()
	local qa = self.qaParent
	if qa == nil then
		qa = self.workspace
	end
	if qa == nil then
		return
	end
	local sig = string.format(
		"%d|%d|%.1f|%.2f|%.2f|%.2f|%s|%d",
		if self.enabled then 1 else 0,
		if self._env.underwater then 1 else 0,
		self._depth,
		self._env.indoorFactor,
		self._env.rainExposure,
		self._env.intensity,
		self._zone or "",
		if self._spatialSound ~= nil then 1 else 0
	)
	if sig == self._lastPublishSig then
		return
	end
	self._lastPublishSig = sig
	setAttr(qa, "UnderwaterAudioEnabled", self.enabled)
	setAttr(qa, "UnderwaterAudioUnderwater", self._env.underwater)
	setAttr(qa, "UnderwaterAudioDepth", self._depth)
	setAttr(qa, "UnderwaterAudioCaveFactor", self._env.indoorFactor)
	setAttr(qa, "UnderwaterAudioRainExposure", self._env.rainExposure)
	setAttr(qa, "UnderwaterAudioIntensity", self._env.intensity)
	setAttr(qa, "UnderwaterAudioZone", self._zone or "")
	setAttr(qa, "UnderwaterAudioSpatial", self._spatialSound ~= nil)
end

function UnderwaterAudioController:applyEnvironment(env)
	if type(env) ~= "table" then
		return false
	end
	local ok = UnderwaterAudioController.applyToStormAudio(self.stormAudio, env)
	if ok then
		self._lastStormSig = string.format("%d|%.3f|%.3f|%.3f", if env.underwater then 1 else 0, env.indoorFactor or 0, env.rainExposure or 1, env.intensity or 1)
	end
	return ok
end

function UnderwaterAudioController:update(dt)
	if self._destroyed then
		return self
	end
	local step = clamp(tonumber(dt) or (1 / 30), 0, 0.25)
	self._updates += 1
	local ws = self.workspace

	local underwater
	local depth
	if self._manualUnderwater ~= nil then
		underwater = self._manualUnderwater
		depth = self._manualDepth
	end
	local underwaterAttr = getAttr(ws, "OceanCameraUnderwater")
	local depthAttr = getAttr(ws, "OceanCameraDepth")
	if type(depthAttr) ~= "number" or depthAttr ~= depthAttr then
		depthAttr = nil
	end
	if underwater == nil then
		if type(underwaterAttr) == "boolean" then
			underwater = underwaterAttr
		else
			underwater = (depthAttr or 0) > 0.25
		end
	end
	if depth == nil then
		if depthAttr ~= nil then
			depth = depthAttr
		else
			local camera = self:_resolveCamera()
			if camera ~= nil then
				local ok, pos = pcall(function()
					return camera.CFrame.Position
				end)
				if ok and pos ~= nil then
					depth = -pos.Y -- mean water level is 0
				end
			end
		end
	end
	depth = clamp(tonumber(depth) or 0, 0, 250)
	if not underwater then
		depth = 0
	end
	local indoorAttr = getAttr(ws, "StormIndoorFactor")
	local indoor = clamp(tonumber(indoorAttr) or 0, 0, 1)

	if not self.enabled then
		self:_updateSpatial(step, false)
		return self
	end

	local zoneId = self.zoneId
	if zoneId == nil and UnderwaterConfig ~= nil and underwater then
		zoneId = UnderwaterConfig.classifyDepth(depth)
	end
	self._zone = zoneId
	self._underwater = underwater
	self._depth = depth

	local env = UnderwaterAudioController.computeMix({
		underwater = underwater,
		depth = depth,
		indoorFactor = indoor,
		intensity = 1,
	})
	self._env = env

	-- Guarded StormAudio:setEnvironment only when the mix meaningfully changes.
	local sig = string.format(
		"%d|%.2f|%.2f|%.2f",
		if env.underwater then 1 else 0,
		env.indoorFactor,
		env.rainExposure,
		env.intensity
	)
	if sig ~= self._lastStormSig then
		self._lastStormSig = sig
		UnderwaterAudioController.applyToStormAudio(self.stormAudio, env)
	end

	if self.driveFoley and self.foley ~= nil then
		local indoors = env.underwater or env.indoorFactor >= 0.5
		local foleyZone = if env.underwater then (if (tonumber(depth) or 0) >= 60 then "deep" else "underwater") else if indoors then "cave" else "open"
		if self._lastFoleyIndoors ~= indoors or self._lastFoleyZone ~= foleyZone then
			self._lastFoleyIndoors = indoors
			self._lastFoleyZone = foleyZone
			local okFoley = applyToFoley(self.foley, indoors, foleyZone)
			if not okFoley then
				-- Older StormFoley may only accept indoors boolean.
				pcall(function()
					self.foley:setEnvironment(indoors)
				end)
			end
		end
	end

	self:_updateSpatial(step, env.underwater)
	self:_publish()
	return self
end

function UnderwaterAudioController:getState()
	return {
		Enabled = self.enabled,
		Underwater = self._underwater,
		Depth = self._depth,
		Zone = self._zone,
		Environment = {
			underwater = self._env.underwater,
			indoorFactor = self._env.indoorFactor,
			rainExposure = self._env.rainExposure,
			intensity = self._env.intensity,
		},
		SpatialLayer = self._spatialSound ~= nil,
		SpatialPlaying = self._spatialPlaying,
		Updates = self._updates,
	}
end

function UnderwaterAudioController:destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	if self._spatialSound ~= nil then
		pcall(function()
			self._spatialSound:Stop()
		end)
		pcall(function()
			self._spatialSound:Destroy()
		end)
		self._spatialSound = nil
		self._spatialAnchor = nil
		self._spatialPlaying = false
	end
	self.stormAudio = nil
	self.foley = nil
end

return UnderwaterAudioController
