--!nonstrict
--[[
OceanReflectionController - local-only, fail-safe reflection prototype /
fallback response controller.

Roblox has no public API to sample the live framebuffer for arbitrary
EditableMesh water, and ViewportFrame/SurfaceGui compositing is fragile
(no shadows/post-processing, separate lighting, tricky patch clipping).  This
controller therefore ships the safe bounded fallback path:

  * Feature-gated by Workspace attribute "OceanHeroReflections" (or
    options.enabled).  When disabled it publishes nothing and does no work.
  * Validates camera/player/respawn/underwater/cave state every update; any
    failure disables the response and clears published attributes.
  * Computes planar mirror-camera math from the sampled local water plane via
    OceanOpticsMath for diagnostics/QA, and a bounded environment/specular
    fallback response (Fresnel + roughness + distance + foam) published as
    local-only Workspace/PoolDebug attributes.  It NEVER creates ViewportFrames,
    SurfaceGuis, cloned models or any replicated instances, so a failure can
    never leave a broken mirror rectangle in the scene.
  * Never owns or mutates authoritative water/weather/lighting state.

API:
  OceanReflectionController.new(options)
  controller:start()
  controller:setEnabled(boolean)
  controller:setQualityTier("low" | "medium" | "high")
  controller:refreshTargets()
  controller:update(dt)             -- optional manual tick (RenderStepped auto)
  controller:getStats()
  controller:stop()
  controller:destroy()

Pure helpers (Lune-testable):
  resolveFeatureEnabled, qualityConfig, fallbackReflectionResponse,
  computeMirrorCamera, samplePlane, validateEnvironment
]]

local OceanReflectionController = {}

local DEFAULT_ATTRIBUTE = "OceanHeroReflections"
local DEFAULT_TIER = "medium"

local STATUS_DISABLED = "Disabled"
local STATUS_PROTOTYPE_READY = "PrototypeReady"
local STATUS_RUNNING = "Running"
local STATUS_FAILED = "FailedValidation"

OceanReflectionController.STATUS_DISABLED = STATUS_DISABLED
OceanReflectionController.STATUS_PROTOTYPE_READY = STATUS_PROTOTYPE_READY
OceanReflectionController.STATUS_RUNNING = STATUS_RUNNING
OceanReflectionController.STATUS_FAILED = STATUS_FAILED

local QUALITY = {
	low = { maxDistance = 36, avatarMaxDistance = 18, refreshHz = 10, fallbackStrength = 0.12 },
	medium = { maxDistance = 60, avatarMaxDistance = 28, refreshHz = 15, fallbackStrength = 0.18 },
	high = { maxDistance = 90, avatarMaxDistance = 40, refreshHz = 20, fallbackStrength = 0.24 },
}

local FALLBACK_F0 = ((1.333 - 1.0) / (1.333 + 1.0)) ^ 2

local function finiteNumber(value, fallback)
	if type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge then
		return value
	end
	return fallback
end

local function clamp(value, lower, upper)
	if value < lower then
		return lower
	elseif value > upper then
		return upper
	end
	return value
end

local function smooth01(x)
	x = clamp(finiteNumber(x, 0), 0, 1)
	return x * x * (3 - 2 * x)
end

local function isFiniteVector3(value)
	return typeof(value) == "Vector3"
		and type(value.X) == "number" and value.X == value.X
		and type(value.Y) == "number" and value.Y == value.Y
		and type(value.Z) == "number" and value.Z == value.Z
		and math.abs(value.X) ~= math.huge
		and math.abs(value.Y) ~= math.huge
		and math.abs(value.Z) ~= math.huge
end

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

local Optics = loadSharedModule("OceanOpticsMath", "../shared/OceanOpticsMath")

local function fresnelSchlick(cosTheta)
	if Optics ~= nil and type(Optics.fresnelSchlick) == "function" then
		local ok, value = pcall(Optics.fresnelSchlick, cosTheta)
		if ok and type(value) == "number" and value == value then
			return clamp(value, 0, 1)
		end
	end
	local c = clamp(finiteNumber(cosTheta, 0), 0, 1)
	local oneMinus = 1 - c
	return clamp(FALLBACK_F0 + (1 - FALLBACK_F0) * oneMinus ^ 5, 0, 1)
end

local function mirroredCameraFallback(sourceCF, planePoint, planeNormal)
	local nMag = planeNormal.Magnitude
	if nMag <= 1e-9 then
		return sourceCF
	end
	local n = planeNormal / nMag
	local function reflectPoint(p)
		return p - n * (2 * (p - planePoint):Dot(n))
	end
	local function reflectDir(d)
		return d - n * (2 * d:Dot(n))
	end
	local pos = reflectPoint(sourceCF.Position)
	local look = reflectDir(sourceCF.LookVector)
	local up = reflectDir(sourceCF.UpVector)
	if look.Magnitude <= 1e-9 then
		return sourceCF
	end
	look = look.Unit
	up = up - look * up:Dot(look)
	if up.Magnitude <= 1e-9 then
		return sourceCF
	end
	return CFrame.lookAt(pos, pos + look, up.Unit)
end

--- Resolve whether the feature flag is enabled (explicit option OR attribute).
function OceanReflectionController.resolveFeatureEnabled(workspace, attributeName, explicit)
	if explicit == true then
		return true
	end
	if explicit == false then
		return false
	end
	if workspace == nil or type(workspace.GetAttribute) ~= "function" then
		return false
	end
	local ok, value = pcall(function()
		return workspace:GetAttribute(attributeName or DEFAULT_ATTRIBUTE)
	end)
	return ok and value == true
end

--- Quality tier parameters (bounded distance/cadence/strength).
function OceanReflectionController.qualityConfig(tier)
	if type(tier) == "string" then
		local row = QUALITY[string.lower(tier)]
		if row ~= nil then
			return {
				tier = string.lower(tier),
				maxDistance = row.maxDistance,
				avatarMaxDistance = row.avatarMaxDistance,
				refreshHz = row.refreshHz,
				fallbackStrength = row.fallbackStrength,
			}
		end
	end
	local row = QUALITY[DEFAULT_TIER]
	return {
		tier = DEFAULT_TIER,
		maxDistance = row.maxDistance,
		avatarMaxDistance = row.avatarMaxDistance,
		refreshHz = row.refreshHz,
		fallbackStrength = row.fallbackStrength,
	}
end

--- Bounded environment/specular fallback reflection weight in [0, 0.5].
-- Combines Schlick Fresnel (grazing boost), roughness breakup, distance fade
-- and foam attenuation.  Never returns NaN/inf.
function OceanReflectionController.fallbackReflectionResponse(params)
	if type(params) ~= "table" then
		return 0
	end
	local cosTheta = finiteNumber(params.cosTheta, 0)
	local distance = math.max(finiteNumber(params.distance, math.huge), 0)
	local maxDistance = math.max(finiteNumber(params.maxDistance, 60), 1)
	local roughness = clamp(finiteNumber(params.roughness, 0.42), 0.02, 1)
	local foam = clamp(finiteNumber(params.foam, 0), 0, 1)
	local strength = clamp(finiteNumber(params.strength, 0.18), 0, 1)
	if cosTheta <= 0 or distance >= maxDistance then
		return 0
	end
	local fresnel = fresnelSchlick(cosTheta)
	local roughAtten = 1.0 / (1.0 + roughness * roughness * 4.0)
	local distanceFade = smooth01(1.0 - distance / maxDistance)
	local foamAtten = 1.0 - foam * 0.85
	local weight = strength * (0.20 + 0.80 * fresnel) * roughAtten * distanceFade * foamAtten
	if weight ~= weight or weight == math.huge then
		return 0
	end
	return clamp(weight, 0, 0.5)
end

--- Planar mirror camera for diagnostics/prototype math.  Degenerate inputs
-- return the source CFrame (never NaN).
function OceanReflectionController.computeMirrorCamera(sourceCF, planePoint, planeNormal)
	if typeof(sourceCF) ~= "CFrame" then
		return CFrame.new()
	end
	if not isFiniteVector3(planePoint) or not isFiniteVector3(planeNormal) then
		return sourceCF
	end
	if planeNormal.Magnitude <= 1e-6 then
		return sourceCF
	end
	if Optics ~= nil and type(Optics.mirroredCameraCFrame) == "function" then
		local ok, cf = pcall(Optics.mirroredCameraCFrame, sourceCF, planePoint, planeNormal)
		if ok and typeof(cf) == "CFrame" then
			return cf
		end
	end
	local ok, cf = pcall(mirroredCameraFallback, sourceCF, planePoint, planeNormal)
	if ok and typeof(cf) == "CFrame" then
		return cf
	end
	return sourceCF
end

--- Sample the local water plane from a waveSampler if one is configured.
-- Returns planePoint, planeNormal, foam, valid.
function OceanReflectionController.samplePlane(waveSampler, x, z, time)
	if waveSampler == nil or type(waveSampler.sample) ~= "function" then
		return Vector3.new(x, 0, z), Vector3.new(0, 1, 0), 0, false
	end
	local ok, sample = pcall(waveSampler.sample, Vector3.new(x, 0, z), time)
	if not ok or type(sample) ~= "table" then
		return Vector3.new(x, 0, z), Vector3.new(0, 1, 0), 0, false
	end
	local height = finiteNumber(sample.Height, 0)
	local normal = if isFiniteVector3(sample.Normal) and sample.Normal.Magnitude > 1e-6
		then sample.Normal.Unit
		else Vector3.new(0, 1, 0)
	local foam = clamp(finiteNumber(sample.FoamMask, 0), 0, 1)
	return Vector3.new(x, height, z), normal, foam, sample.Valid ~= false
end

--- Validate environment for the fallback response.  Returns ok, reason.
function OceanReflectionController.validateEnvironment(camera, workspace)
	if camera == nil then
		return false, "camera_missing"
	end
	local cf = nil
	if type(camera) == "table" and camera.CFrame ~= nil then
		cf = camera.CFrame
	else
		local ok, value = pcall(function()
			return camera.CFrame
		end)
		if ok then
			cf = value
		end
	end
	if typeof(cf) ~= "CFrame" then
		return false, "camera_cframe_missing"
	end
	if workspace ~= nil and type(workspace.GetAttribute) == "function" then
		local ok, underwater, inCave = pcall(function()
			return workspace:GetAttribute("OceanCameraUnderwater") == true,
				workspace:GetAttribute("OceanCameraInCave") == true
		end)
		if ok and underwater then
			return false, "camera_underwater"
		end
		if ok and inCave then
			return false, "camera_in_cave"
		end
	end
	return true, "ok"
end

local function getService(name)
	if game == nil or type(game.GetService) ~= "function" then
		return nil
	end
	local ok, service = pcall(game.GetService, game, name)
	if ok and service ~= nil then
		return service
	end
	return nil
end

local function safeGetAttribute(inst, name)
	if inst == nil or type(inst.GetAttribute) ~= "function" then
		return nil
	end
	local ok, value = pcall(inst.GetAttribute, inst, name)
	if ok then
		return value
	end
	return nil
end

local function safeSetAttribute(inst, name, value)
	if inst == nil or type(inst.SetAttribute) ~= "function" then
		return false
	end
	local ok = pcall(inst.SetAttribute, inst, name, value)
	return ok
end

local function findLocalCharacter(player)
	if player == nil then
		return nil
	end
	local ok, character = pcall(function()
		return player.Character
	end)
	return if ok then character else nil
end

function OceanReflectionController.new(options)
	options = if type(options) == "table" then options else {}
	local self = setmetatable({}, { __index = OceanReflectionController })
	self._options = options
	self._player = options.player
	self._cameraProvider = if type(options.cameraProvider) == "function"
		then options.cameraProvider
		else function()
			local ws = getService("Workspace")
			return if ws ~= nil then ws.CurrentCamera else nil
		end
	self._waveSampler = options.waveSampler
	self._workspace = options.workspace or getService("Workspace")
	self._poolDebug = options.poolDebug or (if self._workspace ~= nil then self._workspace:FindFirstChild("PoolDebug") else nil)
	self._attributeName = tostring(options.attributeName or DEFAULT_ATTRIBUTE)
	self._explicitEnabled = if options.enabled == true then true elseif options.enabled == false then false else nil
	self._quality = OceanReflectionController.qualityConfig(options.qualityTier)
	self._status = STATUS_DISABLED
	self._reason = "not_started"
	self._running = false
	self._started = false
	self._connections = {}
	self._accum = 0
	self._stats = {
		updates = 0,
		failures = 0,
		lastUpdateMs = 0,
		target = "None",
		targetDistance = 0,
		weight = 0,
		planeY = 0,
		cosTheta = 0,
		mirrorOk = false,
		tier = self._quality.tier,
		mode = "EnvironmentSpecularFallback",
		viewportFrames = 0,
		clones = 0,
	}
	self._lastPublish = {}
	return self
end

function OceanReflectionController:_isEnabled()
	return OceanReflectionController.resolveFeatureEnabled(
		self._workspace,
		self._attributeName,
		self._explicitEnabled
	)
end

function OceanReflectionController:_clearPublished()
	for key in pairs(self._lastPublish) do
		safeSetAttribute(self._workspace, key, nil)
		safeSetAttribute(self._poolDebug, key, nil)
	end
	self._lastPublish = {}
end

function OceanReflectionController:_publishAttributes(values)
	if self._workspace == nil and self._poolDebug == nil then
		return
	end
	if type(values) == "table" then
		for key, value in pairs(values) do
			safeSetAttribute(self._workspace, key, value)
			safeSetAttribute(self._poolDebug, key, value)
			self._lastPublish[key] = true
		end
	end
end

function OceanReflectionController:_fail(reason)
	self._status = STATUS_FAILED
	self._reason = tostring(reason or "validation_failed")
	self._stats.failures += 1
	self._stats.target = "None"
	self._stats.weight = 0
	self._stats.mirrorOk = false
	self:_clearPublished()
	self:_publishAttributes({
		OceanHeroReflectionState = self._status,
		OceanHeroReflectionReason = self._reason,
		OceanHeroReflectionWeight = 0,
		OceanHeroReflectionMode = "EnvironmentSpecularFallback",
		OceanHeroReflectionValid = false,
	})
end

function OceanReflectionController:_resolveTargets(cameraPos)
	local targets = {}
	if self._workspace ~= nil then
		local character = findLocalCharacter(self._player)
		if character ~= nil then
			local ok, part = pcall(function()
				return character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
			end)
			if ok and part ~= nil then
				local cf = nil
				local okCf, value = pcall(function()
					return part.CFrame
				end)
				if okCf then
					cf = value
				end
				if typeof(cf) == "CFrame" then
					targets[#targets + 1] = {
						kind = "Avatar",
						position = cf.Position,
						cFrame = cf,
						maxDistance = self._quality.avatarMaxDistance,
					}
				end
			end
		end
		-- Nearby local boat proxy (visual root only; no cloning, no children).
		local okBoat, boat = pcall(function()
			return self._workspace:FindFirstChild("StormBoat")
		end)
		if okBoat and boat ~= nil then
			local cf = nil
			local okCf, value = pcall(function()
				if boat:IsA("Model") then
					local primary = boat.PrimaryPart or boat:FindFirstChild("Hull") or boat:FindFirstChild("RootPart")
					if primary ~= nil then
						return primary.CFrame
					end
				end
				return boat.CFrame
			end)
			if okCf then
				cf = value
			end
			if typeof(cf) == "CFrame" then
				targets[#targets + 1] = {
					kind = "Boat",
					position = cf.Position,
					cFrame = cf,
					maxDistance = self._quality.maxDistance,
				}
			end
		end
	end
	-- Choose the closest in-range target (max two patches per client).
	local best, bestDistance = nil, math.huge
	for i = 1, #targets do
		local d = (targets[i].position - cameraPos).Magnitude
		if d <= targets[i].maxDistance and d < bestDistance then
			best = targets[i]
			bestDistance = d
		end
	end
	self._stats.target = if best ~= nil then best.kind else "None"
	self._stats.targetDistance = if best ~= nil then bestDistance else 0
	return best, bestDistance, #targets
end

function OceanReflectionController:refreshTargets()
	local ok, camera = pcall(self._cameraProvider)
	if not ok or camera == nil then
		return false
	end
	local okCf, cf = pcall(function()
		return camera.CFrame
	end)
	if not okCf or typeof(cf) ~= "CFrame" then
		return false
	end
	self._target, self._targetDistance = self:_resolveTargets(cf.Position)
	return self._target ~= nil
end

function OceanReflectionController:update(dt)
	if not self._running then
		return false
	end
	dt = finiteNumber(dt, 0)
	self._accum += math.max(dt, 0)
	local interval = 1 / math.max(self._quality.refreshHz, 1)
	if self._accum < interval then
		return false
	end
	self._accum = 0
	local t0 = os.clock()
	local ok, err = pcall(function()
		if not self:_isEnabled() then
			self._status = STATUS_DISABLED
			self._reason = "flag_disabled"
			self:_clearPublished()
			return
		end
		local okCam, camera = pcall(self._cameraProvider)
		local valid, reason = OceanReflectionController.validateEnvironment(if okCam then camera else nil, self._workspace)
		if not valid then
			self:_fail(reason)
			return
		end
		local cf = camera.CFrame
		local workspace = self._workspace
		local time = if workspace ~= nil and type(workspace.GetServerTimeNow) == "function"
			then workspace:GetServerTimeNow()
			else os.clock()
		local target, distance = self:_resolveTargets(cf.Position)
		if target == nil then
			self._status = STATUS_RUNNING
			self._reason = "no_target"
			self._stats.weight = 0
			self._stats.planeY = 0
			self._stats.mirrorOk = false
			self:_publishAttributes({
				OceanHeroReflectionState = STATUS_RUNNING,
				OceanHeroReflectionReason = "no_target",
				OceanHeroReflectionMode = "EnvironmentSpecularFallback",
				OceanHeroReflectionTarget = "None",
				OceanHeroReflectionWeight = 0,
				OceanHeroReflectionDistance = 0,
				OceanHeroReflectionTier = self._quality.tier,
				OceanHeroReflectionValid = true,
			})
			self._stats.updates += 1
			return
		end
		local planePoint, planeNormal, foam, sampleValid = OceanReflectionController.samplePlane(
			self._waveSampler,
			target.position.X,
			target.position.Z,
			time
		)
		local viewVector = cf.Position - planePoint
		local vMag = viewVector.Magnitude
		local viewDir = if vMag > 1e-6 then viewVector / vMag else Vector3.new(0, 1, 0)
		local cosTheta = clamp(planeNormal:Dot(viewDir), 0, 1)
		local roughness = clamp(
			(self._quality.tier == "high" and 0.34) or (self._quality.tier == "medium" and 0.42) or 0.52,
			0.02,
			1
		)
		local weight = OceanReflectionController.fallbackReflectionResponse({
			cosTheta = cosTheta,
			distance = distance,
			maxDistance = target.maxDistance,
			roughness = roughness,
			foam = foam,
			strength = self._quality.fallbackStrength,
		})
		local mirror = OceanReflectionController.computeMirrorCamera(cf, planePoint, planeNormal)
		local mirrorOk = typeof(mirror) == "CFrame"
		self._status = STATUS_RUNNING
		self._reason = if sampleValid then "ok" else "plane_fallback"
		self._stats.updates += 1
		self._stats.weight = weight
		self._stats.planeY = planePoint.Y
		self._stats.cosTheta = cosTheta
		self._stats.mirrorOk = mirrorOk
		self._stats.lastMirrorCFrame = mirror
		self:_publishAttributes({
			OceanHeroReflectionState = STATUS_RUNNING,
			OceanHeroReflectionReason = self._reason,
			OceanHeroReflectionMode = "EnvironmentSpecularFallback",
			OceanHeroReflectionTarget = target.kind,
			OceanHeroReflectionWeight = weight,
			OceanHeroReflectionDistance = distance,
			OceanHeroReflectionTier = self._quality.tier,
			OceanHeroReflectionPlaneY = planePoint.Y,
			OceanHeroReflectionMirrorCFrame = mirror,
			OceanHeroReflectionValid = true,
		})
	end)
	self._stats.lastUpdateMs = (os.clock() - t0) * 1000
	if not ok then
		self:_fail("update_error")
		if self._options.warnOnError == true then
			warn(string.format("[OceanReflectionController] update failed: %s", tostring(err)))
		end
		return false
	end
	return true
end

function OceanReflectionController:start()
	if self._started then
		return self._status
	end
	self._started = true
	self._running = true
	if not self:_isEnabled() then
		self._status = STATUS_DISABLED
		self._reason = "flag_disabled"
		return self._status
	end
	local ok, errorReason = pcall(function()
		local camera = self._cameraProvider()
		local valid, reason = OceanReflectionController.validateEnvironment(camera, self._workspace)
		if not valid then
			self._status = STATUS_PROTOTYPE_READY
			self._reason = reason
			return
		end
		self._status = STATUS_PROTOTYPE_READY
		self._reason = "validated"
	end)
	if not ok then
		self._status = STATUS_FAILED
		self._reason = "start_error"
		self:_clearPublished()
	end
	-- Update once immediately so the response begins promptly.
	self._accum = 1
	self:update(0)
	-- Optional RenderStepped connection (absent in pure Lune tests).
	local runService = getService("RunService")
	if runService ~= nil and runService.RenderStepped ~= nil then
		local connection
		local okConn, result = pcall(function()
			return runService.RenderStepped:Connect(function(dt)
				self:update(dt)
			end)
		end)
		if okConn and result ~= nil then
			connection = result
			self._connections[#self._connections + 1] = connection
		end
	end
	return self._status
end

function OceanReflectionController:setEnabled(enabled)
	self._explicitEnabled = enabled == true
	if enabled == true then
		if not self._started then
			self:start()
		elseif not self._running then
			self._running = true
		end
		if self._running then
			self._accum = 1
			self:update(0)
		end
	else
		self._status = STATUS_DISABLED
		self._reason = "flag_disabled"
		self._stats.weight = 0
		self:_clearPublished()
	end
	return self._status
end

function OceanReflectionController:setQualityTier(tier)
	self._quality = OceanReflectionController.qualityConfig(tier)
	self._stats.tier = self._quality.tier
	return self._quality.tier
end

function OceanReflectionController:getStats()
	local quality = self._quality
	return {
		status = self._status,
		reason = self._reason,
		enabled = self:_isEnabled(),
		running = self._running,
		tier = quality.tier,
		refreshHz = quality.refreshHz,
		maxDistance = quality.maxDistance,
		avatarMaxDistance = quality.avatarMaxDistance,
		fallbackStrength = quality.fallbackStrength,
		mode = "EnvironmentSpecularFallback",
		viewportFrames = 0,
		clones = 0,
		target = self._stats.target,
		targetDistance = self._stats.targetDistance,
		weight = self._stats.weight,
		planeY = self._stats.planeY,
		cosTheta = self._stats.cosTheta,
		mirrorOk = self._stats.mirrorOk,
		mirrorCFrame = self._stats.lastMirrorCFrame,
		updates = self._stats.updates,
		failures = self._stats.failures,
		lastUpdateMs = self._stats.lastUpdateMs,
		connectionCount = #self._connections,
	}
end

function OceanReflectionController:stop()
	for i = #self._connections, 1, -1 do
		local conn = self._connections[i]
		if conn ~= nil and type(conn.Disconnect) == "function" then
			pcall(function()
				conn:Disconnect()
			end)
		end
		self._connections[i] = nil
	end
	self._connections = {}
	self._running = false
	self._started = false
	self._status = STATUS_DISABLED
	self._reason = "stopped"
	self._stats.weight = 0
	self:_clearPublished()
end

function OceanReflectionController:destroy()
	self:stop()
	self._target = nil
	self._waveSampler = nil
	self._cameraProvider = nil
	self._player = nil
	self._workspace = nil
	self._poolDebug = nil
	self._lastPublish = {}
end

return OceanReflectionController
