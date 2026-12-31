--!strict
--[[
MenuSceneController - camera ownership, Lighting snapshot/restore and the single
centralized motion loop for the TEMPEST TIDE menu set (MenuSceneBuilder output).

One Heartbeat connection per controller drives:
  - camera close -> reveal smoothstep transition (CFrame, Focus and FieldOfView)
  - optional camera idle breathing (autoCameraIdle = true by default; set false and
    call updateCameraIdle(dt, camera) from the host's own RenderStepped for tighter sync)
  - warm lantern flicker (2 PointLights)
  - sway of the flag, hanging cargo and dock lantern (one CFrame write per sway part)
  - MenuWater texture drift (OffsetStudsU / OffsetStudsV)
  - MenuWaterWaves EditableMesh vertex positions, normals and crest tint (bucket-driven)
  - MenuWaterCaustics overlay geometry + Texture.OffsetStuds scroll for white caustic lines
No per-part loops; every phase derives from Workspace:GetServerTimeNow() (server-synced
and deterministic across clients). Reduced motion cuts the reveal, disables idle
breathing, settles flicker to steady brightness and freezes sway and water drift.

Camera ownership rules:
  - setCameraAtClose / moveCameraToReveal take ownership (CameraType = Scriptable).
  - restoreGameplayCamera (or destroy) restores CameraType / FOV / subject from the snapshot.
  - Only one camera is owned at a time; acquiring a different camera releases the old one.
  - destroy() is safe mid-transition, mid-Lighting-apply, or when never used.
]]

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MenuSceneConfig = require(script.Parent.MenuSceneConfig)
local MenuSceneBuilder = require(script.Parent.MenuSceneBuilder)

type BuiltScene = MenuSceneBuilder.BuiltScene
type SwayItem = MenuSceneBuilder.SwayItem

local CamCfg = MenuSceneConfig.Camera
local Motion = MenuSceneConfig.Motion
local LightingSpec = MenuSceneConfig.MenuLightingSpec

export type ControllerOptions = {
	reducedMotion: boolean?,
	applyLighting: boolean?, -- default false: call applyLighting() explicitly (or pass true)
	autoCameraIdle: boolean?, -- default true; false when the host calls updateCameraIdle itself
	sceneMotionPaused: boolean?, -- opt-in opaque loading cover; camera ownership remains active
	sceneMotionCover: (() -> boolean)?, -- releases safely if the actual cover disappears
	timeSource: (() -> number)?, -- default Workspace:GetServerTimeNow (injectable for tests)
}

type CameraSubject = BasePart | Humanoid

type CameraSnapshot = {
	camera: Camera,
	cameraType: Enum.CameraType,
	fieldOfView: number,
	cameraSubject: CameraSubject?,
}

type Transition = {
	fromCF: CFrame,
	toCF: CFrame,
	fromFocus: CFrame,
	toFocus: CFrame,
	fromFOV: number,
	toFOV: number,
	startTime: number,
	duration: number,
	targetState: string,
}

type EffectSnapshot = {
	className: string,
	created: boolean,
	instance: Instance,
	props: { [string]: any },
}

type SkySnapshot = {
	sky: Sky,
	created: boolean,
	props: { [string]: any },
}

local MenuSceneController = {}
MenuSceneController.__index = MenuSceneController

export type MenuSceneController = typeof(setmetatable({} :: {
	scene: BuiltScene,
	reducedMotion: boolean,
	autoCameraIdle: boolean,
	destroyed: boolean,
	_timeSource: () -> number,
	_connection: RBXScriptConnection?,
	_camera: Camera?,
	_cameraState: string, -- "none" | "close" | "reveal" | "transition" | "gameplay"
	_transition: Transition?,
	_baseCF: CFrame?,
	_baseFocus: CFrame?,
	_baseFOV: number?,
	_idleClock: number,
	_sceneMotionPaused: boolean,
	_sceneMotionCover: (() -> boolean)?,
	_waterBucket: number?,
	_causticBucket: number?,
	_snapshot: CameraSnapshot?,
	_restPoseApplied: boolean,
	_lightingApplied: boolean,
	_lightingProps: { [string]: any }?,
	_lightingEffects: { EffectSnapshot }?,
	_lightingDisabled: { EffectSnapshot }?,
	_skySnapshot: SkySnapshot?,
}, MenuSceneController))

--------------------------------------------------------------------------------
-- Motion helpers (pure)
--------------------------------------------------------------------------------

local function flickerWave(t: number, phase: number): number
	local f = Motion.Flicker
	local wave = f.PrimaryWeight * math.sin(t * f.BaseFrequency + phase)
		+ f.SecondaryWeight * math.sin(t * f.SecondaryFrequency + phase * 1.7)
		+ f.TertiaryWeight * math.sin(t * f.TertiaryFrequency + phase * 0.6)
	return wave
end

local function poseSway(item: SwayItem, t: number): CFrame
	local phase = (t * item.frequency + item.phase) * (2 * math.pi)
	local pitch = item.ampPitch * math.sin(phase)
	local yaw = item.ampYaw * math.sin(phase * 0.83 + 0.6)
	local roll = item.ampRoll * math.sin(phase * 1.17 + 1.3)
	return item.pivot * CFrame.Angles(pitch, yaw, roll) * item.offset
end

local function warmBaseBrightness(light: PointLight): number
	local base = light:GetAttribute("BaseBrightness")
	if typeof(base) == "number" then
		return base :: number
	end
	return light.Brightness
end

local function applyWarmFlicker(scene: BuiltScene, t: number)
	local f = Motion.Flicker
	for _, light in ipairs(scene.lights.warm) do
		local isShip = light.Name == "ShipLanternLight"
		local amplitude = if isShip then f.ShipAmplitude else f.KeyAmplitude
		local phase = if isShip then f.ShipPhase else f.KeyPhase
		light.Brightness = warmBaseBrightness(light) * (1 + amplitude * flickerWave(t, phase))
	end
end

local function applyWarmRest(scene: BuiltScene)
	for _, light in ipairs(scene.lights.warm) do
		light.Brightness = warmBaseBrightness(light)
	end
end

local function applySway(scene: BuiltScene, t: number)
	for _, item in ipairs(scene.sway) do
		item.part.CFrame = poseSway(item, t)
	end
end

local function applySwayRest(scene: BuiltScene)
	for _, item in ipairs(scene.sway) do
		item.part.CFrame = item.pivot * item.offset
	end
end

-- Sample the same summed wave field used by applyWaterWaves at one XZ point:
-- returns height plus dh/dx and dh/dz slopes (pure vertical wave sum).
local function sampleWaveAt(wave: any, x: number, z: number, t: number): (number, number, number)
	local h = 0.0
	local sx = 0.0
	local sz = 0.0
	local kx = wave.kx
	local kz = wave.kz
	local omega = wave.omega
	local amp = wave.amp
	local phase = wave.phase
	for i = 1, wave.waveCount do
		local theta = kx[i] * x + kz[i] * z - omega[i] * t + phase[i]
		h += amp[i] * math.sin(theta)
		local slope = amp[i] * math.cos(theta)
		sx += slope * kx[i]
		sz += slope * kz[i]
	end
	return h, sx, sz
end

local TITLE_SHIP_TILT_DAMPING = 0.8
local TITLE_SHIP_MAX_TILT = math.rad(12)

-- The title ship stays anchored at its XZ mooring (no drift or yaw swing) while
-- its hull heaves with local wave height and pitches/rolls to follow the local
-- water-plane normal, matching the MenuWaterWaves mesh deformation.
local function applyShipRide(scene: BuiltScene, t: number)
	local ride = scene.shipRide
	if ride == nil then
		return
	end
	local mesh = ride.mesh
	if mesh == nil or mesh.Parent == nil then
		return
	end
	local wave = scene.water.wave
	local h = 0.0
	local rot = CFrame.Angles(0, ride.yawRadians, 0)
	if wave ~= nil and wave.waveCount > 0 then
		local sx, sz
		h, sx, sz = sampleWaveAt(wave, ride.sampleX, ride.sampleZ, t)
		sx *= TITLE_SHIP_TILT_DAMPING
		sz *= TITLE_SHIP_TILT_DAMPING
		local slopeMag = math.sqrt(sx * sx + sz * sz)
		local maxSlope = math.tan(TITLE_SHIP_MAX_TILT)
		if slopeMag > maxSlope and slopeMag > 1e-6 then
			local scale = maxSlope / slopeMag
			sx *= scale
			sz *= scale
		end
		local normal = Vector3.new(-sx, 1, -sz).Unit
		local yawCF = CFrame.Angles(0, ride.yawRadians, 0)
		local forward = yawCF.LookVector
		local projected = forward - normal * forward:Dot(normal)
		if projected.Magnitude > 1e-4 then
			forward = projected.Unit
		end
		local right = forward:Cross(normal).Unit
		rot = CFrame.fromMatrix(Vector3.zero, right, normal, -forward)
	end
	local worldPos = scene.origin + Vector3.new(ride.anchorX, ride.anchorY + h, ride.anchorZ)
	mesh.CFrame = CFrame.new(worldPos) * rot
end

-- New V1.2 heroes use the existing single scene loop. Art is decorative,
-- no gameplay controller or motion network, and reduced-motion restores rest.
local function applyOverhaulHeroes(scene: BuiltScene,t: number,rest: boolean)
	local records=scene.overhaulHeroMotion
	if not records then return end
	for _,item in ipairs(records) do
		if not item.node.Parent then continue end
		if rest then item.node:PivotTo(item.rest);continue end
		local phase=item.index*1.71
		if item.kind=="Guppy" then
			local h=math.sin(t*.9)*.18
			local field=scene.water.wave
			if field and field.waveCount>0 then
				local localPos=item.rest.Position-scene.origin-MenuSceneConfig.Layout.Water.WaveCenterLocal
				local elevation=sampleWaveAt(field,localPos.X,localPos.Z,t)
				h=elevation*.55
			end
			item.node:PivotTo(item.rest*CFrame.new(0,h,0)*CFrame.Angles(math.sin(t*.67)*.021,0,math.sin(t*.8+1)*.025))
		elseif item.kind=="Fish" then
			-- Small bounded translation in the tank. Do not rotate separately
			-- imported material primitives about different local pivots.
			item.node:PivotTo(CFrame.new(math.sin(t*.75+phase)*.38,math.sin(t*1.13+phase)*.12,math.cos(t*.61+phase)*.18)*item.rest)
		else
			item.node:PivotTo(CFrame.new(0,math.sin(t*1.05+phase)*.20,0)*item.rest)
		end
	end
end

-- Animated EditableMesh wave field: sum of sinusoidal Gerstner-like waves with analytic
-- normals and crest-to-trough vertex tint. Mutates the preallocated position/normal/color
-- tables in place (no new tables) and pushes them to the live EditableMesh.
local function applyWaterWaves(scene: BuiltScene, t: number)
	local wave = scene.water.wave
	if wave == nil or wave.mesh == nil then
		return
	end
	local count = wave.count
	local baseX = wave.baseX
	local baseZ = wave.baseZ
	local positions = wave.positions
	local normals = wave.normals
	local kx = wave.kx
	local kz = wave.kz
	local omega = wave.omega
	local amp = wave.amp
	local phase = wave.phase
	local waveCount = wave.waveCount
	local colors = wave.colors
	local colorLut = wave.colorLut
	local colorSteps = wave.colorSteps
	local invAmp = wave.invAmp
	for j = 1, count do
		local x = baseX[j]
		local z = baseZ[j]
		local h = 0.0
		local sx = 0.0 -- dh/dx
		local sz = 0.0 -- dh/dz
		for i = 1, waveCount do
			local theta = kx[i] * x + kz[i] * z - omega[i] * t + phase[i]
			local sn = math.sin(theta)
			local cs = math.cos(theta)
			local a = amp[i]
			h += a * sn
			local slope = a * cs
			sx += slope * kx[i]
			sz += slope * kz[i]
		end
		local inv = 1 / math.sqrt(sx * sx + sz * sz + 1)
		positions[j] = Vector3.new(x, h, z)
		normals[j] = Vector3.new(-sx * inv, inv, -sz * inv)
		-- Crest-to-trough vertex tint: makes wave bands readable even under flat menu light.
		local hn = 0.5 + 0.5 * h * invAmp
		if hn < 0 then
			hn = 0
		elseif hn > 1 then
			hn = 1
		end
		colors[j] = colorLut[1 + math.floor(hn * (colorSteps - 1) + 0.5)]
	end
	wave.mesh:BatchSetValues(wave.vertexIds, positions)
	wave.mesh:BatchSetValues(wave.normalIds, normals)
	wave.mesh:BatchSetValues(wave.colorIds, colors)
	-- Keep the caustic overlay geometry locked to the same wave deformation.
	local causticMesh = wave.causticMesh
	if causticMesh ~= nil then
		local cVertexIds = wave.causticVertexIds
		local cNormalIds = wave.causticNormalIds
		if cVertexIds ~= nil then
			causticMesh:BatchSetValues(cVertexIds, positions)
		end
		if cNormalIds ~= nil then
			causticMesh:BatchSetValues(cNormalIds, normals)
		end
	end
end

-- Scroll the caustic overlay Texture offsets slowly (two-axis drift, wrapping every
-- CausticTileStuds studs). OffsetStudsU/V are runtime-writable, unlike SurfaceAppearance.
local function applyCausticScroll(scene: BuiltScene, t: number)
	local wave = scene.water.wave
	if wave == nil then
		return
	end
	local texture = wave.causticTexture
	if texture == nil or texture.Parent == nil then
		return
	end
	local speed = Motion.Water.CausticScrollSpeed or Vector2.new(0.045, -0.028)
	local tile = Motion.Water.CausticTileStuds or 44
	texture.OffsetStudsU = (t * speed.X * tile) % tile
	texture.OffsetStudsV = (t * speed.Y * tile) % tile
end

-- Texture.OffsetStudsU/V are expressed in studs, wrapping every StudsPerTile studs.
local function applyWaterDrift(scene: BuiltScene, t: number)
	local w = Motion.Water
	if scene.water.texture ~= nil and scene.water.texture.Parent ~= nil then
		local tile = w.StudsPerTile
		scene.water.texture.OffsetStudsU = (t * w.OffsetSpeed.X * tile.X) % tile.X
		scene.water.texture.OffsetStudsV = (t * w.OffsetSpeed.Y * tile.Y) % tile.Y
	end
	if scene.water.extra ~= nil then
		for _, layer in ipairs(scene.water.extra) do
			local tex = layer.texture
			if tex ~= nil and tex.Parent ~= nil then
				tex.OffsetStudsU = (t * layer.speed.X * layer.tile.X) % layer.tile.X
				tex.OffsetStudsV = (t * layer.speed.Y * layer.tile.Y) % layer.tile.Y
			end
		end
	end
end

local function resetWaterDrift(scene: BuiltScene)
	if scene.water.texture ~= nil and scene.water.texture.Parent ~= nil then
		scene.water.texture.OffsetStudsU = 0
		scene.water.texture.OffsetStudsV = 0
	end
	if scene.water.extra ~= nil then
		for _, layer in ipairs(scene.water.extra) do
			if layer.texture ~= nil and layer.texture.Parent ~= nil then
				layer.texture.OffsetStudsU = 0
				layer.texture.OffsetStudsV = 0
			end
		end
	end
end

--------------------------------------------------------------------------------
-- Construction
--------------------------------------------------------------------------------

function MenuSceneController.new(scene: BuiltScene, options: ControllerOptions?): MenuSceneController
	assert(scene ~= nil, "MenuSceneController.new requires a built scene from MenuSceneBuilder.build")

	local opts: ControllerOptions = options or {}
	local timeSource: () -> number = opts.timeSource or function(): number
		return Workspace:GetServerTimeNow()
	end

	local self = setmetatable({
		scene = scene,
		reducedMotion = opts.reducedMotion == true,
		autoCameraIdle = opts.autoCameraIdle ~= false,
		destroyed = false,
		_timeSource = timeSource,
		_connection = nil :: RBXScriptConnection?,
		_camera = nil :: Camera?,
		_cameraState = "none",
		_transition = nil :: Transition?,
		_baseCF = nil :: CFrame?,
		_baseFocus = nil :: CFrame?,
		_baseFOV = nil :: number?,
		_idleClock = 0,
		_sceneMotionPaused = opts.sceneMotionPaused==true,
		_sceneMotionCover = opts.sceneMotionCover,
		_waterBucket = nil :: number?,
		_causticBucket = nil :: number?,
		_snapshot = nil :: CameraSnapshot?,
		_restPoseApplied = false,
		_lightingApplied = false,
		_lightingProps = nil :: { [string]: any }?,
		_lightingEffects = nil :: { EffectSnapshot }?,
		_lightingDisabled = nil :: { EffectSnapshot }?,
		_skySnapshot = nil :: SkySnapshot?,
	}, MenuSceneController)

	-- Single centralized update loop for the whole set.
	self._connection = RunService.Heartbeat:Connect(function(dt: number)
		self:_step(dt)
	end)

	if self.reducedMotion then
		self:_applyRestPose()
		self._restPoseApplied = true
	end

	if opts.applyLighting == true then
		self:applyLighting()
	end

	return self
end

function MenuSceneController._now(self: MenuSceneController): number
	return self._timeSource()
end

function MenuSceneController._applyRestPose(self: MenuSceneController)
	local scene = self.scene
	applyWarmRest(scene)
	applySwayRest(scene)
	resetWaterDrift(scene)
	applyWaterWaves(scene, 0)
	applyShipRide(scene, 0)
	applyOverhaulHeroes(scene,0,true)
	applyCausticScroll(scene, 0)
end

--------------------------------------------------------------------------------
-- Central loop (one Heartbeat per controller)
--------------------------------------------------------------------------------

function MenuSceneController._step(self: MenuSceneController, dt: number)
	if self.destroyed then
		return
	end
	local scene = self.scene
	local t = self:_now()

	-- Menu camera ownership guard: character respawns / the default camera
	-- script can reset CameraType to Custom while the title is open, which
	-- drops the view back to the gameplay avatar. Reassert our cinematic pose.
	if self._cameraState ~= "none" and self._cameraState ~= "gameplay" then
		local current = Workspace.CurrentCamera
		if current ~= nil and current ~= self._camera and current.Parent ~= nil then
			-- Return the previous local camera before snapshotting the new one.
			-- Otherwise an old camera reused later is still Scriptable/title FOV.
			local oldCamera = self._camera
			if oldCamera ~= nil then self:_releaseCamera(oldCamera, false) end
			self._camera = current
			self._snapshot = {
				camera = current,
				cameraType = current.CameraType,
				fieldOfView = current.FieldOfView,
				cameraSubject = current.CameraSubject,
			}
		end
		local cam = self._camera
		if cam ~= nil and cam.Parent ~= nil then
			if cam.CameraType ~= Enum.CameraType.Scriptable then
				cam.CameraType = Enum.CameraType.Scriptable
				local baseCF = self._baseCF or self.scene.revealCameraCFrame
				cam.CFrame = baseCF
				cam.Focus = self._baseFocus or self.scene.lookAtCFrame
				cam.FieldOfView = self._baseFOV or self.scene.revealFOV
			end
		end
	end

	-- Camera: advance a running transition (landing exactly on the target pose this
	-- frame); otherwise apply idle breathing. The set is never idled mid-transition.
	if self._transition ~= nil then
		self:_advanceTransition(t)
	elseif self.autoCameraIdle and self._camera ~= nil then
		self:updateCameraIdle(dt, self._camera)
	end

	-- Decorative motion is dormant behind an explicitly owned opaque loading cover,
	-- but the camera guard/transition above still owns its established pose.
	if scene.folder.Parent == nil then return end
	if self._sceneMotionPaused then
		local cover=self._sceneMotionCover
		if cover==nil or cover()then return end
		-- Lost, disabled or fading cover: never leave a visible title frozen.
		self:setSceneMotionPaused(false)
	end

	if self.reducedMotion then
		if not self._restPoseApplied then
			self:_applyRestPose()
			self._restPoseApplied = true
		end
		return
	end
	self._restPoseApplied = false

	applyWarmFlicker(scene, t)
	applySway(scene, t)
	applyWaterDrift(scene, t)
	-- Wave vertices/colors refresh at WaveUpdateHz (45 Hz) regardless of client FPS.
	local hz = Motion.Water.WaveUpdateHz or 45
	local bucket = math.floor(t * hz)
	if self._waterBucket ~= bucket then
		self._waterBucket = bucket
		applyWaterWaves(scene, t)
	end
	-- Ship follows the continuous wave sum every frame so its bob/tilt stays
	-- smooth even when the EditableMesh refresh runs at 45 Hz.
	applyShipRide(scene, t)
	applyOverhaulHeroes(scene,t,false)
	-- Caustic outline lines drift at a slower bucket (12 Hz) for cheap smooth scroll.
	local cHz = Motion.Water.CausticUpdateHz or 12
	local cBucket = math.floor(t * cHz)
	if self._causticBucket ~= cBucket then
		self._causticBucket = cBucket
		applyCausticScroll(scene, t)
	end
end

function MenuSceneController._advanceTransition(self: MenuSceneController, now: number)
	local tr = self._transition
	local camera = self._camera
	if tr == nil then
		return
	end
	if camera == nil or camera.Parent == nil then
		-- Camera vanished mid-transition: drop the transition without touching it.
		self._transition = nil
		self._camera = nil
		self._cameraState = "none"
		self._baseCF = nil
		self._baseFocus = nil
		self._baseFOV = nil
		return
	end

	local alpha = math.clamp((now - tr.startTime) / tr.duration, 0, 1)
	local eased = alpha * alpha * (3 - 2 * alpha)

	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = tr.fromCF:Lerp(tr.toCF, eased)
	camera.Focus = tr.fromFocus:Lerp(tr.toFocus, eased)
	camera.FieldOfView = tr.fromFOV + (tr.toFOV - tr.fromFOV) * eased

	if alpha >= 1 then
		self._transition = nil
		self._cameraState = tr.targetState
		self._baseCF = tr.toCF
		self._baseFocus = tr.toFocus
		self._baseFOV = tr.toFOV
		self._idleClock = 0
		camera.CFrame = tr.toCF
		camera.Focus = tr.toFocus
		camera.FieldOfView = tr.toFOV
	end
end

--------------------------------------------------------------------------------
-- Camera API
--------------------------------------------------------------------------------

-- Take camera ownership parked on the board close-up (MapCloseCamera marker).
function MenuSceneController.setCameraAtClose(self: MenuSceneController, camera: Camera?): boolean
	if self.destroyed or camera == nil then
		return false
	end

	-- Releasing a different camera: restore it to its pre-menu state first.
	if self._camera ~= nil and self._camera ~= camera then
		self:_releaseCamera(self._camera, false)
	end

	local snapshot = self._snapshot
	if snapshot == nil or snapshot.camera ~= camera then
		snapshot = {
			camera = camera,
			cameraType = camera.CameraType,
			fieldOfView = camera.FieldOfView,
			cameraSubject = camera.CameraSubject,
		}
		self._snapshot = snapshot
	end

	local scene = self.scene
	self._camera = camera
	self._cameraState = "close"
	self._transition = nil
	self._baseCF = scene.closeCameraCFrame
	self._baseFocus = MenuSceneConfig.Board.ArtCFrame
	self._baseFOV = scene.closeFOV
	self._idleClock = 0

	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = scene.closeFOV
	camera.CFrame = scene.closeCameraCFrame
	camera.Focus = MenuSceneConfig.Board.ArtCFrame
	return true
end

-- Smoothstep pull-back from the current pose to MenuRevealCamera / MenuLookAt.
-- Cancels any in-flight transition (re-targets from the current camera pose).
-- reducedMotion (or duration <= 0) cuts straight to the reveal pose.
function MenuSceneController.moveCameraToReveal(
	self: MenuSceneController,
	camera: Camera?,
	duration: number?,
	reducedMotion: boolean?
): boolean
	if self.destroyed or camera == nil then
		return false
	end

	-- Ensure ownership (acquires at the close pose if the camera was not owned yet).
	if self._camera ~= camera or self._cameraState == "none" or self._cameraState == "gameplay" then
		if not self:setCameraAtClose(camera) then
			return false
		end
	end

	local scene = self.scene
	local cut = reducedMotion
	if cut == nil then
		cut = self.reducedMotion
	elseif cut ~= self.reducedMotion then
		-- Keep the whole set consistent with the explicit flag (idle, flicker, sway, water).
		self:setReducedMotion(cut)
	end
	local total: number = duration or CamCfg.RevealDuration

	local fromCF = camera.CFrame
	local fromFocus = camera.Focus
	local fromFOV = camera.FieldOfView

	if cut or total <= 0 then
		self._transition = nil
		self._cameraState = "reveal"
		self._baseCF = scene.revealCameraCFrame
		self._baseFocus = scene.lookAtCFrame
		self._baseFOV = scene.revealFOV
		self._idleClock = 0
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = scene.revealCameraCFrame
		camera.Focus = scene.lookAtCFrame
		camera.FieldOfView = scene.revealFOV
		return true
	end

	self._cameraState = "transition"
	self._transition = {
		fromCF = fromCF,
		toCF = scene.revealCameraCFrame,
		fromFocus = fromFocus,
		toFocus = scene.lookAtCFrame,
		fromFOV = fromFOV,
		toFOV = scene.revealFOV,
		startTime = self:_now(),
		duration = total,
		targetState = "reveal",
	}
	return true
end

-- Stop a running transition. snapToTarget (default true) jumps to the reveal pose;
-- false holds the current interpolated pose as the new base.
function MenuSceneController.cancelCameraTransition(self: MenuSceneController, snapToTarget: boolean?): boolean
	if self.destroyed then
		return false
	end
	local tr = self._transition
	local camera = self._camera
	if tr == nil or camera == nil then
		return false
	end
	self._transition = nil
	self._cameraState = tr.targetState
	self._idleClock = 0
	if camera.Parent ~= nil then
		if snapToTarget == false then
			self._baseCF = camera.CFrame
			self._baseFocus = camera.Focus
			self._baseFOV = camera.FieldOfView
		else
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = tr.toCF
			camera.Focus = tr.toFocus
			camera.FieldOfView = tr.toFOV
			self._baseCF = tr.toCF
			self._baseFocus = tr.toFocus
			self._baseFOV = tr.toFOV
		end
	end
	return true
end

-- Tiny idle breathing while parked on close or reveal. Safe to call every frame
-- (host-driven when autoCameraIdle = false) or let the controller call it internally.
function MenuSceneController.updateCameraIdle(self: MenuSceneController, dt: number, camera: Camera?): boolean
	if self.destroyed then
		return false
	end
	local cam = camera or self._camera
	if cam == nil or cam ~= self._camera then
		return false
	end
	if self._transition ~= nil or (self._cameraState ~= "close" and self._cameraState ~= "reveal") then
		return false
	end
	local baseCF = self._baseCF
	if baseCF == nil then
		return false
	end
	local baseFocus = self._baseFocus or baseCF
	local baseFOV = self._baseFOV or cam.FieldOfView

	if cam.Parent == nil or cam.CameraType ~= Enum.CameraType.Scriptable then
		return false
	end

	if self.reducedMotion then
		-- Hold perfectly still.
		cam.CFrame = baseCF
		cam.Focus = baseFocus
		cam.FieldOfView = baseFOV
		return false
	end

	self._idleClock += math.max(dt, 0)
	local t = self._idleClock
	local idle = CamCfg.Idle
	local pos = CFrame.new(
		idle.PositionAmplitude * math.sin(t * idle.PositionSpeed),
		idle.PositionAmplitude * 0.7 * math.sin(t * idle.PositionSpeed * 1.31 + 1.1),
		0
	)
	local rot = CFrame.Angles(
		math.rad(idle.PitchDegrees) * math.sin(t * idle.RotationSpeed * 0.93 + 0.4),
		math.rad(idle.YawDegrees) * math.sin(t * idle.RotationSpeed),
		math.rad(idle.RollDegrees) * math.sin(t * idle.RotationSpeed * 0.77 + 1.7)
	)
	cam.CFrame = baseCF * pos * rot
	cam.Focus = baseFocus
	cam.FieldOfView = baseFOV
	return true
end

function MenuSceneController._releaseCamera(self: MenuSceneController, camera: Camera, restoreSubject: boolean)
	local snapshot = self._snapshot
	local matches = snapshot ~= nil and snapshot.camera == camera
	if camera.Parent ~= nil then
		if restoreSubject then
			camera.FieldOfView = if matches then (snapshot :: CameraSnapshot).fieldOfView else CamCfg.GameplayDefaultFOV
			camera.CameraType = Enum.CameraType.Custom
			local subject: CameraSubject? = nil
			if matches then
				subject = (snapshot :: CameraSnapshot).cameraSubject
			end
			if subject ~= nil then
				camera.CameraSubject = subject
			end
		elseif matches then
			-- Handing off to another camera: put this one back the way we found it.
			camera.CameraType = (snapshot :: CameraSnapshot).cameraType
			camera.FieldOfView = (snapshot :: CameraSnapshot).fieldOfView
			local subject = (snapshot :: CameraSnapshot).cameraSubject
			if subject ~= nil then
				camera.CameraSubject = subject
			end
		else
			camera.CameraType = Enum.CameraType.Custom
		end
	end
	if matches then
		self._snapshot = nil
	end
end

-- Hand the camera back to gameplay, optionally following `character`.
-- Restores the pre-menu FOV / subject from the snapshot.
function MenuSceneController.restoreGameplayCamera(
	self: MenuSceneController,
	camera: Camera?,
	character: Model?
): boolean
	if self.destroyed then
		return false
	end
	local cam = camera or self._camera
	if cam == nil then
		return false
	end

	local snapshot = self._snapshot
	local matches = snapshot ~= nil and snapshot.camera == cam
	self._transition = nil
	self._cameraState = "gameplay"
	self._baseCF = nil
	self._baseFocus = nil
	self._baseFOV = nil
	self._idleClock = 0

	if cam.Parent ~= nil then
		if character ~= nil then
			cam.CameraType = Enum.CameraType.Custom
			cam.FieldOfView = if matches then (snapshot :: CameraSnapshot).fieldOfView else CamCfg.GameplayDefaultFOV
			local subject: CameraSubject? = character:FindFirstChildOfClass("Humanoid")
			if subject == nil then
				subject = character.PrimaryPart
			end
			if subject ~= nil then
				cam.CameraSubject = subject
			end
		else
			self:_releaseCamera(cam, true)
		end
	end

	self._snapshot = nil
	if self._camera == cam then
		self._camera = nil
	end
	return true
end

function MenuSceneController.getCameraState(self: MenuSceneController): string
	return self._cameraState
end

--------------------------------------------------------------------------------
-- Scene visibility + reduced motion
--------------------------------------------------------------------------------

function MenuSceneController.setSceneVisible(self: MenuSceneController, visible: boolean): boolean
	if self.destroyed or self.scene.destroyed then
		return false
	end
	local folder = self.scene.folder
	if visible then
		if folder.Parent == nil then
			folder.Parent = self.scene.parent
		end
		self._restPoseApplied = false
	elseif folder.Parent ~= nil then
		folder.Parent = nil
	end
	return true
end

-- Hide/show the 3D SurfaceGui artwork only (frame, stand and harbor stay visible).
-- MenuUI can call setBoardArtVisible(false) when its own 2D MenuBoard covers the
-- board area, avoiding double parchment/logo.
function MenuSceneController.setBoardArtVisible(self: MenuSceneController, visible: boolean): boolean
	if self.destroyed then
		return false
	end
	self.scene.setBoardArtVisible(visible)
	return true
end

-- Hide/show only the 3D wordmark + emblem (map/frame stay visible). Voyage
-- pages use the full opening for their own header/buttons.
function MenuSceneController.setBoardLogoVisible(self: MenuSceneController, visible: boolean): boolean
	if self.destroyed then
		return false
	end
	if type(self.scene.setBoardLogoVisible) == "function" then
		self.scene.setBoardLogoVisible(visible)
	end
	return true
end

-- The host releases this gate before its first visible pre-roll. Reset
-- update buckets so the first live sample uses the same current server time
-- rather than replaying skipped animation ticks.
function MenuSceneController.setSceneMotionPaused(self: MenuSceneController,paused: boolean)
	if self.destroyed or self._sceneMotionPaused==(paused==true)then return end
	self._sceneMotionPaused=paused==true
	if not self._sceneMotionPaused then
		self._sceneMotionCover=nil
		self._waterBucket=nil
		self._causticBucket=nil
	end
end

function MenuSceneController.setReducedMotion(self: MenuSceneController, enabled: boolean)
	if self.destroyed then
		return
	end
	local value = enabled == true
	if self.reducedMotion == value then
		return
	end
	self.reducedMotion = value
	if value then
		-- Cut any in-flight reveal to its destination and settle the set.
		if self._transition ~= nil then
			self:cancelCameraTransition(true)
		end
		self:_applyRestPose()
		self._restPoseApplied = true
		if self._camera ~= nil then
			self:updateCameraIdle(0, self._camera)
		end
	else
		self._restPoseApplied = false
	end
end

--------------------------------------------------------------------------------
-- Lighting snapshot / restore (global Lighting is untouched until applyLighting)
--------------------------------------------------------------------------------

function MenuSceneController.applyLighting(self: MenuSceneController): boolean
	if self.destroyed then
		return false
	end
	if self._lightingApplied then
		return true
	end

	local lightingAny = Lighting :: any
	local propSnapshot: { [string]: any } = {}
	for propName, value in pairs(LightingSpec.Properties) do
		propSnapshot[propName] = lightingAny[propName]
		lightingAny[propName] = value
	end

	-- Native skybox moon: reuse the existing Sky or create ONE "MenuStormSky".
	-- MenuStormVfx later swaps only the six face properties on this same Sky, so its
	-- MoonTextureId / MoonAngularSize / CelestialBodiesShown stay intact.
	local skyProps = (LightingSpec :: any).Sky
	if typeof(skyProps) == "table" then
		local sky = Lighting:FindFirstChildOfClass("Sky")
		local created = false
		if sky == nil then
			local newSky = Instance.new("Sky")
			newSky.Name = "MenuStormSky"
			newSky.Parent = Lighting
			sky = newSky
			created = true
		end
		local skyAny = sky :: any
		local skySnap: { [string]: any } = {}
		for propName, value in pairs(skyProps) do
			if not created then
				skySnap[propName] = skyAny[propName]
			end
			skyAny[propName] = value
		end
		self._skySnapshot = {
			sky = sky :: Sky,
			created = created,
			props = skySnap,
		}
	end

	local effectSnapshots: { EffectSnapshot } = {}
	for className, values in pairs(LightingSpec.Effects) do
		local existing = Lighting:FindFirstChildOfClass(className)
		local created = false
		local target: Instance
		if existing ~= nil then
			target = existing
		else
			local inst = Instance.new(className)
			inst.Name = "MenuScene" .. className
			inst.Parent = Lighting
			target = inst
			created = true
		end
		local targetAny = target :: any
		local snap: { [string]: any } = {}
		for propName, value in pairs(values :: { [string]: any }) do
			if not created then
				snap[propName] = targetAny[propName]
			end
			targetAny[propName] = value
		end
		table.insert(effectSnapshots, {
			className = className,
			created = created,
			instance = target,
			props = snap,
		})
	end

	-- Temporarily disable existing sun rays / depth of field so they do not fight the set.
	local disabledSnapshots: { EffectSnapshot } = {}
	for _, className in ipairs(LightingSpec.DisableEffects) do
		local existing = Lighting:FindFirstChildOfClass(className)
		if existing ~= nil and existing.Parent ~= nil then
			local existingAny = existing :: any
			local enabled = existingAny.Enabled
			if typeof(enabled) == "boolean" then
				table.insert(disabledSnapshots, {
					className = className,
					created = false,
					instance = existing,
					props = { Enabled = enabled },
				})
				existingAny.Enabled = false
			end
		end
	end

	self._lightingProps = propSnapshot
	self._lightingEffects = effectSnapshots
	self._lightingDisabled = disabledSnapshots
	self._lightingApplied = true
	return true
end

function MenuSceneController.restoreLighting(self: MenuSceneController): boolean
	if not self._lightingApplied then
		return false
	end

	local lightingAny = Lighting :: any
	local props = self._lightingProps
	if props ~= nil then
		for propName, value in pairs(props) do
			lightingAny[propName] = value
		end
	end

	local effects = self._lightingEffects
	if effects ~= nil then
		for _, snap in ipairs(effects) do
			if snap.created then
				if snap.instance.Parent ~= nil then
					snap.instance:Destroy()
				end
			elseif snap.instance.Parent ~= nil then
				local targetAny = snap.instance :: any
				for propName, value in pairs(snap.props) do
					targetAny[propName] = value
				end
			end
		end
	end

	local skySnap = self._skySnapshot
	if skySnap ~= nil then
		if skySnap.created then
			if skySnap.sky.Parent ~= nil then
				skySnap.sky:Destroy()
			end
		elseif skySnap.sky.Parent ~= nil then
			local skyAny = skySnap.sky :: any
			for propName, value in pairs(skySnap.props) do
				skyAny[propName] = value
			end
		end
		self._skySnapshot = nil
	end

	local disabled = self._lightingDisabled
	if disabled ~= nil then
		for _, snap in ipairs(disabled) do
			if snap.instance.Parent ~= nil then
				local targetAny = snap.instance :: any
				for propName, value in pairs(snap.props) do
					targetAny[propName] = value
				end
			end
		end
	end

	self._lightingProps = nil
	self._lightingEffects = nil
	self._lightingDisabled = nil
	self._lightingApplied = false
	return true
end

function MenuSceneController.isLightingApplied(self: MenuSceneController): boolean
	return self._lightingApplied
end

--------------------------------------------------------------------------------
-- Teardown
--------------------------------------------------------------------------------

-- Stops the loop, releases the camera (restoring its snapshot), restores Lighting
-- if applied, and destroys the built folder. Safe to call multiple times and at any
-- point in a transition.
function MenuSceneController.destroy(self: MenuSceneController)
	if self.destroyed then
		return
	end
	self.destroyed = true

	local connection = self._connection
	if connection ~= nil then
		connection:Disconnect()
		self._connection = nil
	end

	self._transition = nil

	local camera = self._camera
	if camera ~= nil then
		local snapshot = self._snapshot
		if camera.Parent ~= nil then
			if snapshot ~= nil and snapshot.camera == camera then
				camera.CameraType = snapshot.cameraType
				camera.FieldOfView = snapshot.fieldOfView
				if snapshot.cameraSubject ~= nil then
					camera.CameraSubject = snapshot.cameraSubject
				end
			else
				camera.CameraType = Enum.CameraType.Custom
			end
		end
		self._camera = nil
	end
	self._snapshot = nil
	self._cameraState = "none"
	self._baseCF = nil
	self._baseFocus = nil
	self._baseFOV = nil

	self:restoreLighting()
	if not self.scene.destroyed then
		self.scene.destroy()
	end
	table.clear(self.scene.sway)
end

return MenuSceneController
