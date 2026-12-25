--!nonstrict
--[[
ShipCameraController - third-person ship follow camera.

Intro (before NormalSailing): unchanged cinematic follow. The camera trails
behind/above the ship using a yaw-flattened ship-space offset (0, 8.5, 24),
looks at root + (0, 4, -6) in ship space and widens FOV 68 -> 76 as the bow
nears the waterfall gate (~90 studs). Event-driven impact impulses (intro
wall impacts + bow/hull wave slams) use a small, capped, fast-decaying
envelope and are exactly zero when reduced motion is requested (TT_ReducedMotion
player or Workspace attr). No constant wave shake, no motion blur.

Sailing (NormalSailing): when the local Humanoid occupies HelmSeat the orbit
camera follows the ship (free-look, no helmOccupied gating).  When the local
Humanoid is NOT at the helm (walking the deck or passenger) the controller
releases the camera completely: CameraType=Custom, CameraSubject=humanoid and
the pre-ship FOV/Focus are restored, and no CFrame is written so Roblox's own
character camera is free.  Seat occupancy is polled ~10 Hz and switched
seamlessly; re-taking the helm reacquires the Scriptable orbit camera without
a jolt.  QA PlayerGui attributes ShipCameraMode ("ship"|"character") and
ShipCameraOrbitEnabled report the live mode.
  * Right-mouse drag (MouseButton2 + GetMouseDelta, MouseBehavior locked to
    LockCurrentPosition; previous MouseBehavior restored on release / unseat /
    modal / respawn / stop / destroy).
  * Mouse wheel zoom, target distance 30..105 (default 74).
  * Gamepad right stick orbit (0.15 radial deadzone, dt-based).
  * Touch drag inside the designated camera region (filter supplied by HUD);
    two-finger pinch zoom (also +/- via zoomBy()).
  * Pitch clamp -12..75 deg (never far below the hull), plus a per-frame
    sea-surface clamp on the orbit pitch (the obstruction ray ignores water),
    yaw relative to flattened ship heading, exponential damping.
  * Obstruction: terrain/cave raycast excludes root/seats/character/ocean/VFX;
    ship geometry (masts, sails, hull) is tested analytically against its
    oriented part boxes so it can block the camera without pinning the default
    chase view behind the rigging.
  * BindToRenderStep after the default camera priority; unbinds on stop().
  * camera.CFrame and camera.Focus updated every frame; existing waterfall FOV
    and impact shake preserved.

API: new(ship, opts) / start() / stop() / destroy() / applyImpact(strength, kind) /
     onImpact(strength) (legacy alias -> applyImpact("generic")) /
     getImpactState() / setState(state) / orbitBy(dYaw, dPitch) / zoomBy(delta) /
     setZoomTarget(distance) / setTouchRegionFilter(fn) / getOrbitState()
     Impulse kinds: "bow" | "hull" | "side" | "generic". Zero amplitude when
     reduced motion is enabled; pure envelope exported as
     ShipCameraController.evaluateImpact(strength, kind, elapsed, amplitude, reducedMotion).
]]

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ShipCameraController = {}
ShipCameraController.__index = ShipCameraController

local DEFAULTS = {
	BaseFOV = 68,
	WaterfallFOV = 76,
	-- Intro cinematic framing: far enough behind/above the 56-stud ship that
	-- the whole vessel + cave/waterfall read and the seated Helm character
	-- (z ~ +21) never occludes the view.
	OffsetBack = 54,
	OffsetUp = 24,
	IntroLookUp = 8,
	IntroLookForward = 8,
	-- Sailing orbit look target (unchanged orbit framing).
	LookUp = 4,
	LookForward = 6,
	PositionSharpness = 2.4,
	LookSharpness = 4.5,
	FOVSharpness = 2.2,
	-- Sailing camera follows the ship heading with a slight first-order lag
	-- (~1/e response time) so the horizon stays calmer than the hull yaw.
	YawFollowLag = 0.34,
	MinYawFollowLag = 0.25,
	MaxYawFollowLag = 0.45,
	ShakeAmplitude = 0.55,
	MaxImpactAmplitude = 0.9,
	MaxImpactStrength = 1.0,
	FovNearDistance = 90,

	-- Orbit tuning
	MinDistance = 30,
	MaxDistance = 105,
	DefaultDistance = 74,
	-- Never pitch the orbit far below the hull (config values below
	-- MaxPitchDownDeg are clamped in new()). Sea-level clamp is applied
	-- per-frame in _update via clampPitchAboveSea.
	MinPitchDeg = -12,
	MaxPitchDeg = 75,
	SeaClearance = 2.5,
	ShipBlockClearance = 3.0,
	SeatCheckInterval = 0.1,
	DefaultPitchDeg = 14,
	OrbitSharpness = 7.5,
	OrbitLookSharpness = 9.0,
	CollisionSharpness = 26.0,
	CollisionMargin = 0.8,
	MinCollisionDistance = 4.0,
	YawSensitivity = 0.0052,
	PitchSensitivity = 0.0040,
	TouchSensitivityScale = 1.5,
	StickOrbitSpeed = 2.4,
	StickPitchSpeed = 1.6,
	StickDeadzone = 0.15,
	ZoomStep = 7.0,
	QaPublishInterval = 0.2,
	RayFilterRefreshInterval = 1.0,
}

local GATE_FALLBACK = Vector3.new(-420, 0, 270)
local DEFAULT_FORWARD = Vector3.new(0, 0, -1)
local UP = Vector3.new(0, 1, 0)
local RENDER_STEP_NAME = "ShipCameraControllerOrbit"
local SEA_LEVEL_Y = 0
local MAX_PITCH_DOWN_DEG = -12

-- Event-driven impact impulse profiles. All decay fast (< 0.4 s) and are
-- amplitude-capped by evaluateImpact, so no sustained wave shake is possible.
local IMPACT_KINDS = {
	bow = { amplitudeScale = 1.0, duration = 0.24, frequency = 1.0, lateral = 0.35, vertical = 1.0 },
	hull = { amplitudeScale = 0.85, duration = 0.28, frequency = 0.85, lateral = 1.0, vertical = 0.7 },
	side = { amplitudeScale = 0.75, duration = 0.22, frequency = 1.1, lateral = 1.0, vertical = 0.45 },
	generic = { amplitudeScale = 1.0, duration = 0.35, frequency = 1.0, lateral = 0.5, vertical = 0.75 },
}
local IMPACT_KIND_ALIASES = {
	bow = "bow",
	bowimpact = "bow",
	greenwater = "bow",
	hull = "hull",
	hullimpact = "hull",
	waveimpact = "hull",
	side = "side",
	sideslap = "side",
	sidewater = "side",
	generic = "generic",
	impact = "generic",
}
ShipCameraController.ImpactKinds = IMPACT_KINDS
ShipCameraController.MaxImpactAmplitude = DEFAULTS.MaxImpactAmplitude
ShipCameraController.MaxImpactStrength = DEFAULTS.MaxImpactStrength

local function finiteNumber(value, fallback)
	local n = tonumber(value)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return fallback
	end
	return n
end

function ShipCameraController.resolveImpactKind(kind)
	if type(kind) == "string" then
		local key = kind:lower():gsub("[%s_%-%.]", "")
		local resolved = IMPACT_KIND_ALIASES[key]
		if resolved ~= nil then
			return resolved
		end
	end
	return "generic"
end

-- Pure impulse envelope. Returns plain numbers (no Vector3) so tests can run
-- without Roblox instances. Reduced motion => exactly zero offset/envelope.
function ShipCameraController.evaluateImpact(strength, kind, elapsed, amplitude, reducedMotion)
	local profile = IMPACT_KINDS[ShipCameraController.resolveImpactKind(kind)] or IMPACT_KINDS.generic
	local s = math.clamp(finiteNumber(strength, 0), 0, DEFAULTS.MaxImpactStrength)
	local e = math.max(0, finiteNumber(elapsed, 0))
	local amp = math.clamp(finiteNumber(amplitude, DEFAULTS.ShakeAmplitude), 0, DEFAULTS.MaxImpactAmplitude)
	if reducedMotion == true or s <= 0 or amp <= 0 or e >= profile.duration then
		return { X = 0, Y = 0, Z = 0, Envelope = 0, Amplitude = 0 }
	end
	local t = e / profile.duration
	local decay = (1 - t) * (1 - t)
	local envelope = math.min(amp * profile.amplitudeScale * s * decay, DEFAULTS.MaxImpactAmplitude)
	local phase = e * profile.frequency
	return {
		X = math.sin(phase * 57.0) * envelope * profile.lateral,
		Y = math.cos(phase * 49.0) * envelope * profile.vertical * 0.75,
		Z = math.sin(phase * 63.0 + 1.3) * envelope * 0.35,
		Envelope = envelope,
		Amplitude = amp,
	}
end

-- Pure: wrapped yaw angle in (-pi, pi].
local function wrapAngle(rad)
	rad = finiteNumber(rad, 0)
	local twoPi = math.pi * 2
	rad = rad % twoPi
	if rad > math.pi then
		rad -= twoPi
	end
	return rad
end

-- Pure: ship heading yaw from a flattened forward vector (forward = -Z at 0).
function ShipCameraController.yawFromForward(lookVector)
	if lookVector == nil then
		return 0
	end
	local x = finiteNumber(lookVector.X, 0)
	local z = finiteNumber(lookVector.Z, 0)
	if math.abs(x) < 1.0e-6 and math.abs(z) < 1.0e-6 then
		return 0
	end
	return math.atan2(-x, -z)
end

-- Pure: flattened forward vector for a heading yaw (inverse of yawFromForward).
function ShipCameraController.forwardFromYaw(yaw)
	local y = finiteNumber(yaw, 0)
	return Vector3.new(-math.sin(y), 0, -math.cos(y))
end

-- Pure: one exponential follow step toward the ship heading yaw. The heading
-- target is wrapped to (-pi, pi] and the response time is the first-order lag
-- in seconds (new() clamps the configurable value to 0.25..0.45 s).
function ShipCameraController.stepFollowYaw(currentYaw, targetYaw, dt, lagSeconds)
	local current = finiteNumber(currentYaw, 0)
	local target = finiteNumber(targetYaw, current)
	local step = math.max(0, finiteNumber(dt, 0))
	local lag = math.max(0.05, finiteNumber(lagSeconds, DEFAULTS.YawFollowLag))
	if step <= 0 then
		return wrapAngle(current)
	end
	local delta = wrapAngle(target - current)
	local alpha = 1 - math.exp(-step / lag)
	return wrapAngle(current + delta * alpha)
end

-- Pure: clamp a configured heading-follow lag into the accepted 0.25..0.45 s band.
function ShipCameraController.clampFollowYawLag(lagSeconds)
	return math.clamp(
		finiteNumber(lagSeconds, DEFAULTS.YawFollowLag),
		DEFAULTS.MinYawFollowLag,
		DEFAULTS.MaxYawFollowLag
	)
end

-- Pure: minimum orbit pitch (radians) that keeps the eye at or above the sea
-- surface. The eye sits at lookTarget + dir * distance with dir.Y = sin(pitch).
function ShipCameraController.minPitchAboveSea(targetY, distance, seaY, clearance)
	targetY = finiteNumber(targetY, 0)
	distance = math.max(finiteNumber(distance, 0), 0)
	seaY = finiteNumber(seaY, SEA_LEVEL_Y)
	clearance = math.max(finiteNumber(clearance, DEFAULTS.SeaClearance), 0)
	if distance <= 1.0e-3 then
		return 0
	end
	local maxDrop = math.max(0, targetY - (seaY + clearance))
	return -math.asin(math.clamp(maxDrop / distance, -1, 1))
end

-- Pure: clamp pitch so the resulting orbit eye stays above the sea surface.
function ShipCameraController.clampPitchAboveSea(pitch, targetY, distance, seaY, clearance)
	pitch = finiteNumber(pitch, 0)
	local floorPitch = ShipCameraController.minPitchAboveSea(targetY, distance, seaY, clearance)
	if pitch < floorPitch then
		return floorPitch
	end
	return pitch
end

local function obbSlab(o, d, h, tMin, tMax)
	if math.abs(d) < 1.0e-8 then
		if o < -h or o > h then
			return nil
		end
		return tMin, tMax
	end
	local inv = 1 / d
	local t1 = (-h - o) * inv
	local t2 = (h - o) * inv
	if t1 > t2 then
		t1, t2 = t2, t1
	end
	if t1 > tMin then
		tMin = t1
	end
	if t2 < tMax then
		tMax = t2
	end
	if tMin > tMax then
		return nil
	end
	return tMin, tMax
end

-- Pure ray vs oriented box (slab test). origin/direction are in box-local
-- space, halfSize is the half extents. Returns entry/exit distance or nil.
function ShipCameraController.rayOBB(origin, direction, halfSize)
	if origin == nil or direction == nil or halfSize == nil then
		return nil
	end
	local ox, oy, oz = finiteNumber(origin.X, 0), finiteNumber(origin.Y, 0), finiteNumber(origin.Z, 0)
	local dx, dy, dz = finiteNumber(direction.X, 0), finiteNumber(direction.Y, 0), finiteNumber(direction.Z, 0)
	local hx = math.abs(finiteNumber(halfSize.X, 0))
	local hy = math.abs(finiteNumber(halfSize.Y, 0))
	local hz = math.abs(finiteNumber(halfSize.Z, 0))
	local tMin, tMax = 0, math.huge
	tMin, tMax = obbSlab(ox, dx, hx, tMin, tMax)
	if tMin == nil then
		return nil
	end
	tMin, tMax = obbSlab(oy, dy, hy, tMin, tMax)
	if tMin == nil then
		return nil
	end
	tMin, tMax = obbSlab(oz, dz, hz, tMin, tMax)
	if tMin == nil then
		return nil
	end
	return tMin, tMax
end

-- Pure: decide whether a ship part box blocks the camera eye at `distance`
-- along the target->camera ray. Returns the pull-in distance when the eye
-- would sit inside the box or right behind it (within clearance); a box fully
-- in front of a distant camera (foreground rigging) does not block.
function ShipCameraController.resolveShipBoxBlock(tEntry, tExit, distance, clearance, margin, minDistance)
	if tEntry == nil or tExit == nil then
		return nil
	end
	tEntry = finiteNumber(tEntry, 0)
	tExit = finiteNumber(tExit, 0)
	distance = finiteNumber(distance, 0)
	clearance = math.max(finiteNumber(clearance, DEFAULTS.ShipBlockClearance), 0)
	margin = math.max(finiteNumber(margin, DEFAULTS.CollisionMargin), 0)
	minDistance = math.max(finiteNumber(minDistance, DEFAULTS.MinCollisionDistance), 0)
	if distance <= tEntry or distance >= tExit + clearance then
		return nil
	end
	return math.max(minDistance, tEntry - margin)
end

-- Workspace containers/parts that must never obstruct the sailing camera.
local CAMERA_EXCLUDE_NAMES = {
	"OceanUnderlay",
	"StormBoatVfx",
	"StormFoamVfx",
	"StormSprayRig",
	"StormSpray",
	"StormOcean",
	"Ocean",
	"OceanVfx",
	"PoolDebug",
	"DecorativeVfx",
}

local function resolveConfig(opts)
	if opts and opts.config ~= nil then
		return opts.config
	end
	local ok, mod = pcall(function()
		return require(script.Parent:WaitForChild("ShipConfig", 5))
	end)
	if ok and type(mod) == "table" then
		return mod
	end
	return nil
end

local function findGatePart()
	local intro = Workspace:FindFirstChild("IntroSequence")
	local wf = intro ~= nil and intro:FindFirstChild("WaterfallSystem") or nil
	local plane = wf ~= nil and wf:FindFirstChild("WaterfallGatePlane") or nil
	if plane ~= nil and plane:IsA("BasePart") then
		return plane
	end
	return nil
end

local function rotateAroundY(v, angle)
	local c = math.cos(angle)
	local s = math.sin(angle)
	return Vector3.new(v.X * c + v.Z * s, v.Y, -v.X * s + v.Z * c)
end

local function deadzoneAxis(x, y, dz)
	local mag = math.sqrt(x * x + y * y)
	if mag <= dz or mag < 1.0e-5 then
		return 0, 0
	end
	local scaled = (mag - dz) / (1 - dz)
	local inv = 1 / mag
	return x * inv * scaled, y * inv * scaled
end

function ShipCameraController.new(ship, opts)
	opts = opts or {}
	local config = resolveConfig(opts)
	local camCfg = (config and config.Camera) or {}
	local self = setmetatable({}, ShipCameraController)
	self.ship = ship
	self.config = config
	self.player = opts.player or Players.LocalPlayer

	self.baseFOV = camCfg.BaseFOV or DEFAULTS.BaseFOV
	self.waterfallFOV = camCfg.WaterfallFOV or DEFAULTS.WaterfallFOV
	self.offsetBack = opts.offsetBack or DEFAULTS.OffsetBack
	self.offsetUp = opts.offsetUp or DEFAULTS.OffsetUp
	self.lookUp = DEFAULTS.LookUp
	self.lookForward = DEFAULTS.LookForward
	self.introLookUp = DEFAULTS.IntroLookUp
	self.introLookForward = DEFAULTS.IntroLookForward
	self.positionSharpness = camCfg.PositionSharpness or DEFAULTS.PositionSharpness
	self.lookSharpness = camCfg.LookSharpness or DEFAULTS.LookSharpness
	self.fovSharpness = camCfg.FOVSharpness or DEFAULTS.FOVSharpness
	self.yawFollowLag = ShipCameraController.clampFollowYawLag(
		camCfg.FollowYawLag or camCfg.YawFollowLag or camCfg.CameraYawFollowLag or DEFAULTS.YawFollowLag
	)
	self.shakeAmplitude = math.clamp(finiteNumber(camCfg.ShakeAmplitude, DEFAULTS.ShakeAmplitude), 0, DEFAULTS.MaxImpactAmplitude)
	self.fovNearDistance = DEFAULTS.FovNearDistance

	-- Orbit tuning (new ShipConfig.Camera fields guarded with defaults).
	self.orbitMinDistance = camCfg.OrbitMinDistance or camCfg.MinDistance or DEFAULTS.MinDistance
	self.orbitMaxDistance = camCfg.OrbitMaxDistance or camCfg.MaxDistance or DEFAULTS.MaxDistance
	local defaultDist = camCfg.OrbitDefaultDistance or camCfg.DefaultDistance or camCfg.OrbitDistance or DEFAULTS.DefaultDistance
	self.orbitTargetDistance = math.clamp(defaultDist, self.orbitMinDistance, self.orbitMaxDistance)
	self.orbitDistance = self.orbitTargetDistance
	local minPitchDeg = finiteNumber(
		camCfg.OrbitMinPitchDeg or camCfg.MinPitchDeg or DEFAULTS.MinPitchDeg,
		DEFAULTS.MinPitchDeg
	)
	-- Never allow a configured deep negative pitch (the sea ray ignores water,
	-- so -55 deg would put the eye far below the surface).
	minPitchDeg = math.clamp(minPitchDeg, MAX_PITCH_DOWN_DEG, 89)
	local maxPitchDeg = math.clamp(
		finiteNumber(camCfg.OrbitMaxPitchDeg or camCfg.MaxPitchDeg or DEFAULTS.MaxPitchDeg, DEFAULTS.MaxPitchDeg),
		MAX_PITCH_DOWN_DEG,
		89
	)
	if maxPitchDeg < minPitchDeg then
		maxPitchDeg = minPitchDeg
	end
	self.minPitch = math.rad(minPitchDeg)
	self.maxPitch = math.rad(maxPitchDeg)
	self.seaLevelY = SEA_LEVEL_Y
	self.seaClearance = DEFAULTS.SeaClearance
	self.shipBlockClearance = DEFAULTS.ShipBlockClearance
	self.orbitYaw = 0
	self.followYaw = nil
	self.followYawTarget = nil
	self.orbitPitch = math.clamp(math.rad(camCfg.DefaultPitchDeg or DEFAULTS.DefaultPitchDeg), self.minPitch, self.maxPitch)
	self.orbitSharpness = camCfg.OrbitSharpness or DEFAULTS.OrbitSharpness
	self.orbitLookSharpness = camCfg.OrbitLookSharpness or DEFAULTS.OrbitLookSharpness
	self.collisionSharpness = camCfg.CollisionSharpness or DEFAULTS.CollisionSharpness
	self.collisionMargin = camCfg.CollisionMargin or DEFAULTS.CollisionMargin
	self.minCollisionDistance = camCfg.MinCollisionDistance or DEFAULTS.MinCollisionDistance
	self.yawSensitivity = camCfg.OrbitYawSensitivity or camCfg.YawSensitivity or DEFAULTS.YawSensitivity
	self.pitchSensitivity = camCfg.OrbitPitchSensitivity or camCfg.PitchSensitivity or DEFAULTS.PitchSensitivity
	self.touchSensitivity = self.yawSensitivity * DEFAULTS.TouchSensitivityScale
	self.stickOrbitSpeed = camCfg.GamepadOrbitSpeed or camCfg.StickOrbitSpeed or DEFAULTS.StickOrbitSpeed
	self.stickPitchSpeed = camCfg.GamepadPitchSpeed or DEFAULTS.StickPitchSpeed
	self.stickDeadzone = camCfg.GamepadDeadzone or camCfg.StickDeadzone or DEFAULTS.StickDeadzone
	self.zoomStep = camCfg.ZoomStep or DEFAULTS.ZoomStep

	self.started = false
	self.inputConns = nil
	self.state = "CaveIdle"
	self.orbitEnabled = false
	self.cameraMode = "ship"
	self.shipCameraActive = true
	self.helmSeated = nil
	self.lastSeatCheckAt = 0
	self.savedCamera = nil
	self.afterSternClear = false
	self.gatePos = GATE_FALLBACK
	self.gatePart = nil
	self.gateCheckAt = 0

	self.initialized = false
	self.currentPos = nil
	self.currentLook = nil
	self.currentFov = self.baseFOV
	self.currentFocus = nil

	-- Event-driven impact impulse state (never a persistent ambient shake).
	self.impactStrength = 0
	self.impactKind = "generic"
	self.impactDuration = IMPACT_KINDS.generic.duration
	self.impactStart = -100

	-- Orbit input state
	self.mouseDragging = false
	self.mouseLocked = false
	self.savedMouseBehavior = nil
	self.activeTouch = nil
	self.lastTouchPos = nil
	self.pinchActive = false
	self.pinchStartDistance = nil
	self.touchRegionFilter = nil
	self.cameraObstructed = false

	-- Cached obstruction query
	self.rayParams = nil
	self.filterList = {}
	self.shipBoxes = {}
	self.rayFilterAt = 0

	self.lastQaAt = 0
	self.playerGui = nil
	return self
end

function ShipCameraController:_isReducedMotion()
	local player = self.player
	if player ~= nil and player:GetAttribute("TT_ReducedMotion") == true then
		return true
	end
	if Workspace:GetAttribute("TT_ReducedMotion") == true then
		return true
	end
	return false
end

function ShipCameraController:_refreshGate(now)
	if now < self.gateCheckAt then
		return
	end
	self.gateCheckAt = now + 1.0
	local part = findGatePart()
	if part ~= nil then
		self.gatePart = part
		self.gatePos = part.Position
	end
end

function ShipCameraController:_getRoot()
	local ship = self.ship
	if ship == nil then
		return nil
	end
	local root = ship.root
	if root ~= nil and root.Parent ~= nil then
		return root
	end
	local model = ship.model
	if model ~= nil then
		return model.PrimaryPart or model:FindFirstChild("ShipRoot")
	end
	return nil
end

function ShipCameraController:_getBowPos(rootPos, flatFwd)
	local bowRef = self.ship and self.ship.bowRef
	if bowRef ~= nil then
		local ok, pos = pcall(function()
			return bowRef.WorldPosition
		end)
		if ok and typeof(pos) == "Vector3" then
			return pos
		end
	end
	return rootPos + flatFwd * 28
end

function ShipCameraController:_helmOccupied()
	local ship = self.ship
	if ship == nil or ship.seats == nil then
		return true
	end
	local helmSeat = ship.seats.Helm
	if helmSeat == nil then
		return true
	end
	local character = self.player ~= nil and self.player.Character or nil
	local humanoid = character ~= nil and character:FindFirstChildOfClass("Humanoid") or nil
	if humanoid == nil then
		return false
	end
	return helmSeat.Occupant == humanoid
end

function ShipCameraController:_getHumanoid()
	local character = self.player ~= nil and self.player.Character or nil
	if character == nil then
		return nil
	end
	return character:FindFirstChildOfClass("Humanoid")
end

function ShipCameraController:_captureCameraBaseline()
	if self.savedCamera ~= nil then
		return
	end
	local cam = Workspace.CurrentCamera
	if cam == nil then
		return
	end
	local ok, data = pcall(function()
		return {
			cameraType = cam.CameraType,
			subject = cam.CameraSubject,
			fov = cam.FieldOfView,
			focus = cam.Focus,
		}
	end)
	if ok and type(data) == "table" then
		self.savedCamera = data
	end
end

function ShipCameraController:_updateSeatOccupancy(now, force)
	if not force and now - self.lastSeatCheckAt < DEFAULTS.SeatCheckInterval then
		return self.helmSeated
	end
	self.lastSeatCheckAt = now
	self.helmSeated = self:_helmOccupied() == true
	return self.helmSeated
end

function ShipCameraController:_setOrbitEnabled(enabled)
	enabled = enabled == true
	if enabled ~= self.orbitEnabled then
		self.orbitEnabled = enabled
		if not enabled then
			self:_releaseAllInput()
		end
		self:_publishQa(true)
	end
end

function ShipCameraController:_applyCharacterCamera()
	local cam = Workspace.CurrentCamera
	if cam == nil then
		return
	end
	local saved = self.savedCamera
	local humanoid = self:_getHumanoid()
	pcall(function()
		cam.CameraType = Enum.CameraType.Custom
		if humanoid ~= nil then
			cam.CameraSubject = humanoid
		elseif saved ~= nil and saved.subject ~= nil then
			cam.CameraSubject = saved.subject
		end
		cam.FieldOfView = if saved ~= nil and type(saved.fov) == "number" then saved.fov else self.baseFOV
		if saved ~= nil and saved.focus ~= nil then
			cam.Focus = saved.focus
		end
	end)
end

function ShipCameraController:_releaseShipCamera()
	local wasActive = self.shipCameraActive
	local wasCharacter = self.cameraMode == "character"
	self.shipCameraActive = false
	self.cameraMode = "character"
	self.followYaw = nil
	self.followYawTarget = nil
	self:_releaseAllInput()
	self:_setOrbitEnabled(false)
	self:_applyCharacterCamera()
	if wasActive or not wasCharacter then
		self:_publishQa(true)
	end
end

function ShipCameraController:_activateShipCamera()
	if self.shipCameraActive and self.cameraMode == "ship" then
		return
	end
	self:_captureCameraBaseline()
	self.shipCameraActive = true
	self.cameraMode = "ship"
	-- Snap to the new orbit framing on the first ship-camera frame (no stale lerp
	-- from the pre-unseat orbit position, and no jolt on re-acquire).
	self.initialized = false
	self.currentPos = nil
	self.currentLook = nil
	self.followYaw = nil
	self.followYawTarget = nil
	local cam = Workspace.CurrentCamera
	if cam ~= nil then
		pcall(function()
			cam.CameraType = Enum.CameraType.Scriptable
		end)
	end
	self:_publishQa(true)
end

function ShipCameraController:_isModalOpen()
	if GuiService ~= nil and GuiService.MenuIsOpen == true then
		return true
	end
	local ok, box = pcall(function()
		return UserInputService:GetFocusedTextBox()
	end)
	return ok and box ~= nil
end

-- Mouse lock lifecycle ---------------------------------------------------------
function ShipCameraController:_lockMouse()
	if self.mouseLocked then
		return
	end
	self.savedMouseBehavior = UserInputService.MouseBehavior
	pcall(function()
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
	end)
	self.mouseLocked = true
	self.mouseDragging = true
end

function ShipCameraController:_releaseDrag()
	if self.mouseLocked or self.mouseDragging then
		self.mouseDragging = false
		self.mouseLocked = false
		local prev = self.savedMouseBehavior
		self.savedMouseBehavior = nil
		pcall(function()
			UserInputService.MouseBehavior = prev or Enum.MouseBehavior.Default
		end)
	end
end

function ShipCameraController:_releaseTouch()
	self.activeTouch = nil
	self.lastTouchPos = nil
	self.pinchActive = false
	self.pinchStartDistance = nil
end

function ShipCameraController:_releaseAllInput()
	self:_releaseDrag()
	self:_releaseTouch()
end

-- Orbit input ------------------------------------------------------------------
function ShipCameraController:orbitBy(deltaYaw, deltaPitch)
	if type(deltaYaw) ~= "number" or deltaYaw ~= deltaYaw then
		deltaYaw = 0
	end
	if type(deltaPitch) ~= "number" or deltaPitch ~= deltaPitch then
		deltaPitch = 0
	end
	self.orbitYaw = self.orbitYaw + deltaYaw
	if self.orbitYaw > math.pi then
		self.orbitYaw -= math.pi * 2
	elseif self.orbitYaw < -math.pi then
		self.orbitYaw += math.pi * 2
	end
	self.orbitPitch = math.clamp(self.orbitPitch + deltaPitch, self.minPitch, self.maxPitch)
end

function ShipCameraController:zoomBy(delta)
	if type(delta) ~= "number" or delta ~= delta then
		return
	end
	self:setZoomTarget(self.orbitTargetDistance + delta)
end

function ShipCameraController:setZoomTarget(distance)
	if type(distance) ~= "number" or distance ~= distance then
		return
	end
	self.orbitTargetDistance = math.clamp(distance, self.orbitMinDistance, self.orbitMaxDistance)
end

-- Guide-compatible external orbit/zoom API (Input Action System / custom input).
function ShipCameraController:setOrbitInput(delta: Vector2)
	if typeof(delta) ~= "Vector2" then
		return
	end
	local dx, dy = delta.X, delta.Y
	if dx ~= dx or dx == math.huge or dx == -math.huge then
		dx = 0
	end
	if dy ~= dy or dy == math.huge or dy == -math.huge then
		dy = 0
	end
	if self.orbitEnabled then
		self:orbitBy(-dx * self.yawSensitivity, -dy * self.pitchSensitivity)
	end
end

function ShipCameraController:setOrbitEnabled(enabled: boolean)
	self.apiOrbitEnabled = enabled == true
	if not self.apiOrbitEnabled then
		self:_releaseAllInput()
		self:_setOrbitEnabled(false)
	end
end

function ShipCameraController:setZoomInput(amount: number)
	if type(amount) ~= "number" or amount ~= amount then
		return
	end
	self:zoomBy(amount)
end

function ShipCameraController:setTouchRegionFilter(filter)
	self.touchRegionFilter = if type(filter) == "function" then filter else nil
end

function ShipCameraController:_touchAllowed(pos)
	if pos == nil then
		return false
	end
	local filter = self.touchRegionFilter
	if filter == nil then
		return true
	end
	local ok, allowed = pcall(filter, pos)
	return ok and allowed ~= false
end

function ShipCameraController:_onInputBegan(input, gameProcessed)
	if not self.started or not self.orbitEnabled or gameProcessed then
		return
	end
	local t = input.UserInputType
	if t == Enum.UserInputType.MouseButton2 then
		if not self:_isModalOpen() then
			self:_lockMouse()
		end
	elseif t == Enum.UserInputType.Touch then
		if not self:_isModalOpen() and self.activeTouch == nil then
			local pos = input.Position
			if self:_touchAllowed(pos) then
				self.activeTouch = input
				self.lastTouchPos = Vector2.new(pos.X, pos.Y)
			end
		end
	end
end

function ShipCameraController:_onInputChanged(input)
	if not self.started or not self.orbitEnabled then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		if not self:_isModalOpen() then
			self:zoomBy(-input.Position.Z * self.zoomStep)
		end
	elseif input.UserInputType == Enum.UserInputType.Touch and input == self.activeTouch then
		if self.pinchActive then
			self.lastTouchPos = Vector2.new(input.Position.X, input.Position.Y)
			return
		end
		local pos = Vector2.new(input.Position.X, input.Position.Y)
		local last = self.lastTouchPos
		self.lastTouchPos = pos
		if last ~= nil then
			local dx = pos.X - last.X
			local dy = pos.Y - last.Y
			if dx ~= 0 or dy ~= 0 then
				self:orbitBy(-dx * self.touchSensitivity, dy * self.touchSensitivity)
			end
		end
	end
end

function ShipCameraController:_onInputEnded(input)
	if self.activeTouch ~= nil and input == self.activeTouch then
		self.activeTouch = nil
		self.lastTouchPos = nil
	end
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		self:_releaseDrag()
	end
end

function ShipCameraController:_onTouchPinch(_positions, scale, _velocity, state)
	if not self.started or not self.orbitEnabled then
		return
	end
	if self:_isModalOpen() then
		self.pinchActive = false
		return
	end
	if state == Enum.UserInputState.Begin then
		self.pinchActive = true
		self.pinchStartDistance = self.orbitTargetDistance
		return
	end
	if state == Enum.UserInputState.Change then
		if not self.pinchActive then
			self.pinchActive = true
			self.pinchStartDistance = self.orbitTargetDistance
			return
		end
		local s = tonumber(scale) or 1
		if s > 0.05 and self.pinchStartDistance ~= nil then
			self:setZoomTarget(self.pinchStartDistance / s)
		end
		return
	end
	if state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		self.pinchActive = false
		self.pinchStartDistance = nil
	end
end

function ShipCameraController:_readGamepadOrbit()
	local xSum, ySum = 0, 0
	local found = false
	local pads = nil
	local okPads, res = pcall(function()
		return UserInputService:GetConnectedGamepads()
	end)
	if okPads and type(res) == "table" then
		pads = res
	end
	if pads == nil then
		pads = {
			Enum.UserInputType.Gamepad1,
			Enum.UserInputType.Gamepad2,
			Enum.UserInputType.Gamepad3,
			Enum.UserInputType.Gamepad4,
		}
	end
	for _, pad in ipairs(pads) do
		local ok, state = pcall(function()
			return UserInputService:GetGamepadState(pad)
		end)
		if ok and type(state) == "table" then
			local stick = state[Enum.KeyCode.Thumbstick2]
			if stick ~= nil and stick.Position ~= nil then
				local x, y = deadzoneAxis(stick.Position.X, stick.Position.Y, self.stickDeadzone)
				if x ~= 0 or y ~= 0 then
					xSum += x
					ySum += y
					found = true
				end
			end
		end
	end
	if not found then
		return 0, 0
	end
	return math.clamp(xSum, -1, 1), math.clamp(ySum, -1, 1)
end

function ShipCameraController:_updateOrbitInput(dt)
	if not self.orbitEnabled then
		self:_releaseDrag()
		return
	end
	if self:_isModalOpen() then
		self:_releaseDrag()
		self:_releaseTouch()
		return
	end

	-- Mouse drag: delta per frame while button held.
	if self.mouseDragging then
		if not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
			self:_releaseDrag()
		else
			local delta = UserInputService:GetMouseDelta()
			if delta.X ~= 0 or delta.Y ~= 0 then
				self:orbitBy(-delta.X * self.yawSensitivity, delta.Y * self.pitchSensitivity)
			end
		end
	end

	-- Gamepad right stick orbit (dt based, 0.15 deadzone).
	local gx, gy = self:_readGamepadOrbit()
	if gx ~= 0 or gy ~= 0 then
		self:orbitBy(-gx * self.stickOrbitSpeed * dt, -gy * self.stickPitchSpeed * dt)
	end
end

-- Obstruction raycast ----------------------------------------------------------
function ShipCameraController:_refreshRayFilter(now)
	if self.rayParams ~= nil and now < self.rayFilterAt then
		return
	end
	self.rayFilterAt = now + DEFAULTS.RayFilterRefreshInterval
	if self.rayParams == nil then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.IgnoreWater = true
		params.RespectCanCollide = true
		self.rayParams = params
	end
	local list = self.filterList
	if list == nil then
		list = {}
		self.filterList = list
	end
	table.clear(list)

	local ship = self.ship
	if ship ~= nil then
		-- Only the root part and seats are excluded from the terrain ray so the
		-- orbiting camera never collides with the pivot it orbits around. The
		-- rest of ExistingShip (masts/sails/hull) is tested analytically below.
		if ship.root ~= nil then
			table.insert(list, ship.root)
		end
		if ship.seats ~= nil then
			for _, seat in pairs(ship.seats) do
				if seat ~= nil then
					table.insert(list, seat)
				end
			end
		end
	end
	local character = self.player ~= nil and self.player.Character or nil
	if character ~= nil then
		table.insert(list, character)
	end
	local cam = Workspace.CurrentCamera
	if cam ~= nil then
		table.insert(list, cam)
	end
	for _, name in ipairs(CAMERA_EXCLUDE_NAMES) do
		local inst = Workspace:FindFirstChild(name)
		if inst ~= nil then
			table.insert(list, inst)
		end
	end
	local okTag, tagged = pcall(function()
		return CollectionService:GetTagged("DistanceCullDecorativeVFX")
	end)
	if okTag and type(tagged) == "table" then
		for _, inst in ipairs(tagged) do
			table.insert(list, inst)
		end
	end
	self.rayParams.FilterDescendantsInstances = list

	-- Collect oriented boxes for ship geometry (masts, sails, hull, deckhouse,
	-- collision proxies). Ship visual/collision parts are CanQuery=false, so a
	-- Roblox raycast can never see them; we test their boxes directly. Thin
	-- ropes/rigging and small fittings are skipped via the mid-size filter.
	local boxes = self.shipBoxes
	if boxes == nil then
		boxes = {}
		self.shipBoxes = boxes
	end
	table.clear(boxes)
	local model = ship and ship.model
	local root = self:_getRoot()
	if model ~= nil and root ~= nil then
		local seats = ship.seats
		local okSeat, seatSet = pcall(function()
			local set = {}
			if seats ~= nil then
				for _, seat in pairs(seats) do
					if seat ~= nil then
						set[seat] = true
					end
				end
			end
			return set
		end)
		if not okSeat or type(seatSet) ~= "table" then
			seatSet = {}
		end
		local okDesc, descendants = pcall(function()
			return model:GetDescendants()
		end)
		local rootCF = root.CFrame
		if okDesc and type(descendants) == "table" then
			for _, part in ipairs(descendants) do
				if part ~= root and part ~= character and seatSet[part] ~= true and part:IsA("BasePart") then
					local okSize, size = pcall(function()
						return part.Size
					end)
					local okCF, cf = pcall(function()
						return part.CFrame
					end)
					if okSize and okCF and typeof(size) == "Vector3" and cf ~= nil then
						local x, y, z = size.X, size.Y, size.Z
						local maxDim = math.max(x, y, z)
						local minDim = math.min(x, y, z)
						local midDim = x + y + z - maxDim - minDim
						if maxDim >= 4 and midDim >= 0.5 then
							-- Root-relative box transform so the boxes follow the
							-- moving ship between 1 Hz refreshes.
							local okInv, inv = pcall(function()
								return cf:Inverse() * rootCF
							end)
							if okInv and inv ~= nil then
								boxes[#boxes + 1] = {
									inv = inv,
									half = Vector3.new(x * 0.5, y * 0.5, z * 0.5),
								}
							end
						end
					end
				end
			end
		end
	end
end

-- QA state ---------------------------------------------------------------------
function ShipCameraController:_publishQa(force)
	local now = os.clock()
	if not force and now - self.lastQaAt < DEFAULTS.QaPublishInterval then
		return
	end
	self.lastQaAt = now
	if self.playerGui == nil and self.player ~= nil then
		self.playerGui = self.player:FindFirstChildOfClass("PlayerGui")
	end
	local gui = self.playerGui
	if gui == nil then
		return
	end
	gui:SetAttribute("ShipCameraMode", self.cameraMode)
	gui:SetAttribute("ShipCameraOrbitEnabled", self.orbitEnabled == true and self.shipCameraActive == true)
	gui:SetAttribute("ShipCameraState", self.state)
	gui:SetAttribute("ShipCameraYaw", math.deg(self.orbitYaw))
	gui:SetAttribute("ShipCameraFollowYaw", math.deg(self.followYaw or 0))
	gui:SetAttribute("ShipCameraYawFollowLag", self.yawFollowLag)
	gui:SetAttribute("ShipCameraPitch", math.deg(self.orbitPitch))
	gui:SetAttribute("ShipCameraDistance", self.orbitDistance)
	gui:SetAttribute("ShipCameraTargetDistance", self.orbitTargetDistance)
	gui:SetAttribute("ShipCameraDragging", self.mouseDragging == true or self.activeTouch ~= nil)
	gui:SetAttribute("ShipCameraMouseLocked", self.mouseLocked == true)
	gui:SetAttribute("ShipCameraColliding", self.cameraObstructed == true)
	gui:SetAttribute("ShipCameraImpact", self.impactStrength)
	gui:SetAttribute("ShipCameraImpactKind", self.impactKind)
end

function ShipCameraController:getOrbitState()
	return {
		enabled = self.orbitEnabled == true and self.shipCameraActive == true,
		mode = self.cameraMode,
		shipCameraActive = self.shipCameraActive == true,
		helmSeated = self.helmSeated == true,
		yaw = self.orbitYaw,
		followYaw = self.followYaw,
		followYawTarget = self.followYawTarget,
		yawFollowLag = self.yawFollowLag,
		pitch = self.orbitPitch,
		distance = self.orbitDistance,
		targetDistance = self.orbitTargetDistance,
		minDistance = self.orbitMinDistance,
		maxDistance = self.orbitMaxDistance,
		obstructed = self.cameraObstructed == true,
		dragging = self.mouseDragging == true or self.activeTouch ~= nil,
		mouseLocked = self.mouseLocked == true,
		impactStrength = self.impactStrength,
		impactKind = self.impactKind,
	}
end

-- Frame update -----------------------------------------------------------------
function ShipCameraController:_update(dt)
	if not self.started then
		return
	end
	local cam = Workspace.CurrentCamera
	if cam == nil then
		return
	end
	local root = self:_getRoot()
	if root == nil then
		return
	end
	if dt <= 0 then
		dt = 1 / 60
	end
	local now = os.clock()
	self:_refreshGate(now)
	self:_updateSeatOccupancy(now)
	local inSailing = self.state == "NormalSailing"
	local helmSeated = self.helmSeated == true
	local wantShip = (not inSailing) or helmSeated
	self:_setOrbitEnabled(inSailing and helmSeated)
	if not wantShip then
		if self.shipCameraActive then
			self:_releaseShipCamera()
		end
		self:_publishQa(false)
		return
	end
	if not self.shipCameraActive then
		self:_activateShipCamera()
	end

	local rootCF = root.CFrame
	local rootPos = rootCF.Position
	local rawFwd = rootCF.LookVector
	local flatFwd = Vector3.new(rawFwd.X, 0, rawFwd.Z)
	if flatFwd.Magnitude < 1.0e-3 then
		flatFwd = DEFAULT_FORWARD
	else
		flatFwd = flatFwd.Unit
	end

	-- Sailing orbit follows the hull heading with a slight lag (0.25..0.45 s).
	-- The intro cinematic keeps the exact unlagged framing. This only reads
	-- the ship CFrame; the camera never writes rudder or ship yaw.
	if self.orbitEnabled then
		local targetYaw = ShipCameraController.yawFromForward(flatFwd)
		if self.followYaw == nil or not self.initialized then
			self.followYaw = targetYaw
		else
			self.followYaw = ShipCameraController.stepFollowYaw(self.followYaw, targetYaw, dt, self.yawFollowLag)
		end
		self.followYawTarget = targetYaw
		flatFwd = ShipCameraController.forwardFromYaw(self.followYaw)
	else
		self.followYaw = nil
		self.followYawTarget = nil
	end

	local lookTarget = rootPos + UP * self.lookUp + flatFwd * self.lookForward
	local introLookTarget = rootPos + UP * self.introLookUp + flatFwd * self.introLookForward
	local desiredPos = rootPos - flatFwd * self.offsetBack + UP * self.offsetUp
	local posSharpness = self.positionSharpness
	local lookSharpness = self.lookSharpness

	if self.orbitEnabled then
		self:_updateOrbitInput(dt)
		self:_refreshRayFilter(now)

		-- Exponential zoom-distance damping.
		local zoomAlpha = 1 - math.exp(-self.orbitSharpness * dt)
		self.orbitDistance = self.orbitDistance + (self.orbitTargetDistance - self.orbitDistance) * zoomAlpha
		local dist = math.clamp(self.orbitDistance, self.orbitMinDistance, self.orbitMaxDistance)

		-- Orbit direction relative to flattened ship heading, with a dynamic
		-- pitch floor so the eye never drops below the sea surface (the
		-- terrain ray ignores water).
		local behind = -flatFwd
		local seaFloorY = self.seaLevelY + self.seaClearance
		local pitch = ShipCameraController.clampPitchAboveSea(
			self.orbitPitch,
			lookTarget.Y,
			dist,
			self.seaLevelY,
			self.seaClearance
		)
		if pitch > self.orbitPitch then
			self.orbitPitch = math.min(pitch, self.maxPitch)
		end
		pitch = math.min(self.orbitPitch, self.maxPitch)
		local yawed = rotateAroundY(behind, self.orbitYaw)
		local cp = math.cos(pitch)
		local sp = math.sin(pitch)
		local dirToCam = Vector3.new(yawed.X * cp, sp, yawed.Z * cp)

		-- Pull the camera in when terrain / cave geometry blocks it.
		local resolvedDist = dist
		local obstructed = false
		local rayParams = self.rayParams
		if rayParams ~= nil and dist > 0.05 then
			local hit = Workspace:Raycast(lookTarget, dirToCam * dist, rayParams)
			if hit ~= nil then
				obstructed = true
				local pull = math.max(self.minCollisionDistance, hit.Distance - self.collisionMargin)
				resolvedDist = math.min(dist, pull)
			end
		end

		-- Ship geometry obstruction (masts/sails/hull). Parts are
		-- CanQuery=false, so test their oriented boxes analytically. A box
		-- only blocks when the eye would sit inside it or right behind it;
		-- distant foreground rigging does not pin the chase view.
		local shipBoxes = self.shipBoxes
		if shipBoxes ~= nil and #shipBoxes > 0 and resolvedDist > 0.05 then
			local bestPull = nil
			local okRootInv, rootInv = pcall(function()
				return rootCF:Inverse()
			end)
			if okRootInv and rootInv ~= nil then
				local localLook = rootInv * lookTarget
				local localDir = rootInv:VectorToObjectSpace(dirToCam)
				for i = 1, #shipBoxes do
					local box = shipBoxes[i]
					local originLocal = box.inv:PointToObjectSpace(localLook)
					local dirLocal = box.inv:VectorToObjectSpace(localDir)
					local tEntry, tExit = ShipCameraController.rayOBB(originLocal, dirLocal, box.half)
					if tEntry ~= nil then
						local pull = ShipCameraController.resolveShipBoxBlock(
							tEntry,
							tExit,
							resolvedDist,
							self.shipBlockClearance,
							self.collisionMargin,
							self.minCollisionDistance
						)
						if pull ~= nil and pull < resolvedDist and (bestPull == nil or pull < bestPull) then
							bestPull = pull
						end
					end
				end
			end
			if bestPull ~= nil then
				resolvedDist = bestPull
				obstructed = true
			end
		end
		self.cameraObstructed = obstructed

		-- Re-clamp pitch for the resolved (possibly shorter) distance.
		local finalPitch = ShipCameraController.clampPitchAboveSea(
			self.orbitPitch,
			lookTarget.Y,
			resolvedDist,
			self.seaLevelY,
			self.seaClearance
		)
		if finalPitch > self.orbitPitch then
			self.orbitPitch = math.min(finalPitch, self.maxPitch)
		end
		finalPitch = math.min(self.orbitPitch, self.maxPitch)
		if finalPitch ~= pitch then
			cp = math.cos(finalPitch)
			sp = math.sin(finalPitch)
			dirToCam = Vector3.new(yawed.X * cp, sp, yawed.Z * cp)
		end

		desiredPos = lookTarget + dirToCam * resolvedDist
		if desiredPos.Y < seaFloorY then
			desiredPos = Vector3.new(desiredPos.X, seaFloorY, desiredPos.Z)
		end
		posSharpness = if self.cameraObstructed then self.collisionSharpness else self.orbitSharpness
		lookSharpness = self.orbitLookSharpness
	else
		self.cameraObstructed = false
		lookTarget = introLookTarget
		self:_releaseAllInput()
	end

	local up = UP

	if not self.initialized or self.currentPos == nil or self.currentLook == nil then
		self.currentPos = desiredPos
		self.currentLook = lookTarget
		self.initialized = true
	else
		local posAlpha = 1 - math.exp(-posSharpness * dt)
		local lookAlpha = 1 - math.exp(-lookSharpness * dt)
		self.currentPos = self.currentPos + (desiredPos - self.currentPos) * posAlpha
		self.currentLook = self.currentLook + (lookTarget - self.currentLook) * lookAlpha
	end

	-- FOV widens as the bow nears the gate, returns to base after stern clear.
	local targetFov = self.baseFOV
	if not self.afterSternClear then
		local bowPos = self:_getBowPos(rootPos, flatFwd)
		local planarDelta = Vector3.new(bowPos.X - self.gatePos.X, 0, bowPos.Z - self.gatePos.Z)
		local distToGate = planarDelta.Magnitude
		local t = math.clamp(1 - distToGate / self.fovNearDistance, 0, 1)
		targetFov = self.baseFOV + (self.waterfallFOV - self.baseFOV) * t
	end
	local fovAlpha = 1 - math.exp(-self.fovSharpness * dt)
	self.currentFov = self.currentFov + (targetFov - self.currentFov) * fovAlpha

	-- Event-driven, bounded, fast-decaying impact impulse (zero under reduced motion).
	local shakeOffset = Vector3.zero
	if self.impactStrength > 0 then
		local elapsed = now - self.impactStart
		if elapsed >= self.impactDuration then
			self.impactStrength = 0
		else
			local sample = ShipCameraController.evaluateImpact(
				self.impactStrength,
				self.impactKind,
				elapsed,
				self.shakeAmplitude,
				self:_isReducedMotion()
			)
			shakeOffset = Vector3.new(sample.X, sample.Y, sample.Z)
		end
	end

	local eye = self.currentPos + shakeOffset
	local target = self.currentLook + shakeOffset * 0.5
	if (target - eye).Magnitude < 0.05 then
		target = eye + flatFwd
	end
	local lookCF = CFrame.lookAt(eye, target, up)
	local focusCF = CFrame.lookAt(target, target + (target - eye), up)

	pcall(function()
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = lookCF
		cam.Focus = focusCF
		cam.FieldOfView = self.currentFov
	end)
	self.currentFocus = focusCF
	self:_publishQa(false)
end

function ShipCameraController:_connectInput()
	local connections = {}
	local function add(conn)
		if conn ~= nil then
			table.insert(connections, conn)
		end
	end
	add(UserInputService.InputBegan:Connect(function(input, gameProcessed)
		self:_onInputBegan(input, gameProcessed)
	end))
	add(UserInputService.InputChanged:Connect(function(input)
		self:_onInputChanged(input)
	end))
	add(UserInputService.InputEnded:Connect(function(input)
		self:_onInputEnded(input)
	end))
	local okPinch, pinchConn = pcall(function()
		return UserInputService.TouchPinch:Connect(function(positions, scale, velocity, state)
			self:_onTouchPinch(positions, scale, velocity, state)
		end)
	end)
	if okPinch and pinchConn ~= nil then
		add(pinchConn)
	end
	if self.player ~= nil then
		add(self.player.CharacterAdded:Connect(function()
			self:_releaseAllInput()
			self:_updateSeatOccupancy(os.clock(), true)
			task.defer(function()
				if not self.started then
					return
				end
				local inSailing = self.state == "NormalSailing"
				local wantShip = (not inSailing) or self.helmSeated == true
				if not wantShip then
					self:_applyCharacterCamera()
				end
			end)
		end))
	end
	local okLost, lostConn = pcall(function()
		return GuiService.MenuOpened:Connect(function()
			self:_releaseAllInput()
		end)
	end)
	if okLost and lostConn ~= nil then
		add(lostConn)
	end
	self.inputConns = connections
end

function ShipCameraController:_disconnectInput()
	local list = self.inputConns
	self.inputConns = nil
	if list ~= nil then
		for _, conn in ipairs(list) do
			pcall(function()
				conn:Disconnect()
			end)
		end
	end
end

function ShipCameraController:start()
	if self.started then
		return
	end
	self.started = true
	self.initialized = false
	self.followYaw = nil
	self.followYawTarget = nil
	self.impactStrength = 0
	self.cameraMode = "ship"
	self.shipCameraActive = true
	self:_captureCameraBaseline()
	self:_updateSeatOccupancy(os.clock(), true)
	self.orbitEnabled = self.state == "NormalSailing" and self.helmSeated == true
	local cam = Workspace.CurrentCamera
	if cam ~= nil then
		pcall(function()
			cam.CameraType = Enum.CameraType.Scriptable
		end)
	end
	self:_connectInput()
	pcall(function()
		RunService:UnbindFromRenderStep(RENDER_STEP_NAME)
	end)
	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt)
		self:_update(dt)
	end)
	self:_publishQa(true)
end

function ShipCameraController:stop()
	self.started = false
	pcall(function()
		RunService:UnbindFromRenderStep(RENDER_STEP_NAME)
	end)
	self:_disconnectInput()
	self:_releaseAllInput()
	self.impactStrength = 0
	self:_publishQa(true)
end

function ShipCameraController:destroy()
	self:stop()
	self.touchRegionFilter = nil
	self.ship = nil
end

-- Event-driven impact impulse. `strength` is normalized 0..1 (values above 1
-- clamp; NaN/non-numbers are ignored). `kind` selects the profile
-- ("bow" | "hull" | "side" | "generic"). Returns the applied strength (0 when
-- ignored or when reduced motion is enabled: impulse is exactly zero).
function ShipCameraController:applyImpact(strength, kind)
	if self:_isReducedMotion() then
		self.impactStrength = 0
		return 0
	end
	local s = finiteNumber(strength, 0)
	if s <= 0 then
		return 0
	end
	s = math.clamp(s, 0, DEFAULTS.MaxImpactStrength)
	local now = os.clock()
	local remaining = 0
	if self.impactStrength > 0 then
		local elapsed = now - self.impactStart
		if elapsed >= 0 and elapsed < self.impactDuration then
			local remainT = 1 - elapsed / self.impactDuration
			remaining = self.impactStrength * remainT * remainT
		else
			self.impactStrength = 0
		end
	end
	if self.impactStrength <= 0 or s >= remaining then
		local resolved = ShipCameraController.resolveImpactKind(kind)
		self.impactStrength = s
		self.impactKind = resolved
		self.impactDuration = (IMPACT_KINDS[resolved] or IMPACT_KINDS.generic).duration
		self.impactStart = now
	end
	return self.impactStrength
end

-- Legacy alias kept for existing call sites (intro states etc.).
function ShipCameraController:onImpact(strength)
	return self:applyImpact(strength, "generic")
end

function ShipCameraController:getImpactState()
	local now = os.clock()
	local elapsed = math.max(0, now - self.impactStart)
	local active = self.impactStrength > 0 and elapsed < self.impactDuration and not self:_isReducedMotion()
	return {
		strength = if active then self.impactStrength else 0,
		kind = self.impactKind,
		elapsed = elapsed,
		duration = self.impactDuration,
		active = active,
		reducedMotion = self:_isReducedMotion(),
	}
end

function ShipCameraController:setState(state)
	if type(state) ~= "string" then
		return
	end
	local previous = self.state
	self.state = state
	if state == "BowEntersWaterfall" and previous ~= state then
		self:applyImpact(0.5, "bow")
	elseif state == "SternClearsWaterfall" then
		self.afterSternClear = true
		if previous ~= state then
			self:applyImpact(0.6, "hull")
		end
	elseif state == "WorldReveal" or state == "NormalSailing" then
		self.afterSternClear = true
	end
	local inSailing = state == "NormalSailing"
	self:_updateSeatOccupancy(os.clock(), true)
	local helmSeated = self.helmSeated == true
	local wantShip = (not inSailing) or helmSeated
	if wantShip then
		if not self.shipCameraActive then
			self:_activateShipCamera()
		end
	else
		self:_releaseShipCamera()
	end
	self:_setOrbitEnabled(inSailing and helmSeated)
	self:_publishQa(true)
end

return ShipCameraController
