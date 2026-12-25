--!nonstrict
--[[
ShipSailingController - intro drive, sail polar model, keel, rudder and
stability torque for the TEMPEST TIDE ship.

Persistent actuators (created once on the ship root):
  IntroDriveForce   VectorForce  @ ThrustAttachment (horizontal velocity servo)
  SailForce         VectorForce  @ SailForceReference (above CoM -> heel)
  KeelForce         VectorForce  @ KeelForceReference (lateral resistance)
  RudderForce       VectorForce  @ RudderForceReference (aft -> yaw)
  StabilityTorque   Torque       (righting + angular damping + gentle capsize recovery)
  YawAssistTorque   Torque       (capped low-speed steering assist, separate from rudder)

Ship local axes: forward = -Z, starboard = +X, up = +Y.
One RunService.PreSimulation connection drives all of it; no CFrame or
velocity teleports.

The aux motor (controls.AuxMotorEnabled) adds a smoothed forward/reverse drive
on top of the sail polar.  A bidirectional, water-relative speed governor blocks
positive forward force above MaxForwardSpeed and negative forward force below
-MaxReverseSpeed.  Low-speed yaw assist adds a separate capped torque that
fades out by ~7 studs/s and reverses when moving astern.
]]

local ShipSailingController = {}
ShipSailingController.__index = ShipSailingController

-- Sail model tuning constant (max effective apparent wind used for scaling).
-- At 22 studs/s beam reach and default trim this gives ~2.8 studs/s^2 drive.
ShipSailingController.SailMaxWindSpeed = 36.0

-- Guarded fallbacks for controls fields that may not exist in older configs.
ShipSailingController.DefaultMaxForwardSpeed = 32.0
ShipSailingController.DefaultMaxReverseSpeed = 8.0
ShipSailingController.DefaultMaxAuxMotorAccel = 2.4
ShipSailingController.DefaultLowSpeedYawAssist = 0.6
ShipSailingController.DefaultSailMaxAccel = 15.0
ShipSailingController.DefaultSailLateralMaxAccel = 6.0
ShipSailingController.LowSpeedAsternFadeSpeed = 7.0
ShipSailingController.LowSpeedAuthorityFloor = 0.18

local function requireSibling(name)
	local ok, mod = pcall(function()
		if script ~= nil and script.Parent ~= nil then
			return script.Parent:FindFirstChild(name)
		end
		return nil
	end)
	if ok and mod ~= nil then
		local okReq, required = pcall(require, mod)
		if okReq and required ~= nil then
			return required
		end
	end
	local ok2, mod2 = pcall(function()
		return require("./" .. name)
	end)
	if ok2 and mod2 ~= nil then
		return mod2
	end
	local ok3, mod3 = pcall(function()
		return require("./" .. name .. ".luau")
	end)
	if ok3 and mod3 ~= nil then
		return mod3
	end
	return nil
end

local function requireShared(name)
	local ok, mod = pcall(function()
		local rs = game:GetService("ReplicatedStorage")
		local folder = rs:FindFirstChild("OceanShared")
		if folder ~= nil then
			local m = folder:FindFirstChild(name)
			if m ~= nil then
				return require(m)
			end
		end
		return nil
	end)
	if ok and mod ~= nil then
		return mod
	end
	local ok2, mod2 = pcall(function()
		return require("./" .. name)
	end)
	if ok2 then
		return mod2
	end
	return nil
end

local configCache = nil
pcall(function()
	configCache = requireSibling("ShipConfig")
end)

local function approach(current, target, sharpness, dt)
	if dt <= 0 then
		return current
	end
	local alpha = 1 - math.exp(-sharpness * dt)
	if alpha ~= alpha then
		return target
	end
	return current + (target - current) * alpha
end

local function flatten(v, fallback)
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude < 1e-4 then
		return fallback
	end
	return f.Unit
end

local function num(v, fallback)
	if type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge then
		return v
	end
	return fallback
end

-- Pure model functions (exported for tests) -----------------------------------

--- Water-relative forward speed (studs/s) for velocity `(velX, velZ)` and water
-- current `(currentX, currentZ)` projected onto horizontal `forward`.
-- Returns 0 if any component is missing or non-finite.
function ShipSailingController.computeForwardSpeed(velX, velZ, currentX, currentZ, forwardX, forwardZ)
	for i = 1, 6 do
		local v = select(i, velX, velZ, currentX, currentZ, forwardX, forwardZ)
		if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
			return 0
		end
	end
	local s = (velX - currentX) * forwardX + (velZ - currentZ) * forwardZ
	if s ~= s or s == math.huge or s == -math.huge then
		return 0
	end
	return s
end

--- Bidirectional speed governor applied to forward acceleration (studs/s^2).
-- Blocks positive forward force at/above MaxForwardSpeed and negative forward
-- force at/below -MaxReverseSpeed.  `forwardSpeed` must be water-relative.
function ShipSailingController.computeSpeedGovernor(forwardAccel, forwardSpeed, controls)
	local accel = num(forwardAccel, 0)
	local speed = num(forwardSpeed, 0)
	local maxFwd = num(controls and controls.MaxForwardSpeed, ShipSailingController.DefaultMaxForwardSpeed)
	local maxRev = math.abs(num(controls and controls.MaxReverseSpeed, ShipSailingController.DefaultMaxReverseSpeed))
	if accel > 0 and speed >= maxFwd then
		return 0
	end
	if accel < 0 and speed <= -maxRev then
		return 0
	end
	return accel
end

--- Aux motor forward acceleration (studs/s^2) for smoothed `throttle`.
-- Honors controls.AuxMotorEnabled (guarded default true); reverse throttle is
-- scaled down by MaxReverseSpeed/MaxForwardSpeed.
function ShipSailingController.computeAuxMotorAccel(throttle, controls)
	local c = controls or {}
	if c.AuxMotorEnabled == false then
		return 0
	end
	local t = num(throttle, 0)
	if t == 0 then
		return 0
	end
	t = math.clamp(t, -1, 1)
	local maxAccel = math.max(num(c.MaxAuxMotorAccel, ShipSailingController.DefaultMaxAuxMotorAccel), 0)
	local maxFwd = math.max(num(c.MaxForwardSpeed, ShipSailingController.DefaultMaxForwardSpeed), 1e-3)
	local maxRev = math.max(num(c.MaxReverseSpeed, ShipSailingController.DefaultMaxReverseSpeed), 0)
	if t < 0 then
		t *= math.clamp(maxRev / maxFwd, 0.1, 1)
	end
	local accel = t * maxAccel
	if accel ~= accel then
		return 0
	end
	return accel
end

--- Low-speed steering authority: 1 - clamp(|forwardSpeed|/7, 0.18, 1).
-- ~0.82 at rest, falls to 0 by ~7 studs/s; 0 for non-finite speed.
function ShipSailingController.computeLowSpeedAuthority(forwardSpeed, controls)
	if type(forwardSpeed) ~= "number" or forwardSpeed ~= forwardSpeed
		or forwardSpeed == math.huge or forwardSpeed == -math.huge then
		return 0
	end
	local fade = num(controls and controls.LowSpeedYawAssistFadeSpeed, ShipSailingController.LowSpeedAsternFadeSpeed)
	if fade <= 0 then
		return 0
	end
	local ratio = math.clamp(math.abs(forwardSpeed) / fade, ShipSailingController.LowSpeedAuthorityFloor, 1)
	return 1 - ratio
end

--- Signed low-speed yaw-assist angular acceleration about world +Y (rad/s^2).
-- Negative = starboard turn (positive rudder ahead); flips sign when moving
-- astern to match rudder reversal.  Magnitude is separately capped at
-- |LowSpeedYawAssist| (default 0.6), independent of RudderMaxAccel.
function ShipSailingController.computeYawAssist(rudderInput, forwardSpeed, controls)
	local assist = math.abs(num(controls and controls.LowSpeedYawAssist, ShipSailingController.DefaultLowSpeedYawAssist))
	if assist <= 0 then
		return 0
	end
	local rudder = num(rudderInput, 0)
	if rudder == 0 then
		return 0
	end
	rudder = math.clamp(rudder, -1, 1)
	local authority = ShipSailingController.computeLowSpeedAuthority(forwardSpeed, controls)
	if authority <= 0 then
		return 0
	end
	local direction = if type(forwardSpeed) == "number" and forwardSpeed < 0 then -1 else 1
	local alpha = -rudder * direction * assist * authority
	if alpha > assist then
		alpha = assist
	elseif alpha < -assist then
		alpha = -assist
	end
	if alpha ~= alpha then
		return 0
	end
	return alpha
end

--- Sail drive + lateral accel (studs/s^2) for apparent wind `va = wind - pointVel`.
-- Returns driveAccel (signed along `forward`) and lateralAccel (signed along `right`).
-- Uses q = 0.5 * AirDensity * min(|Va_horiz|, SailMaxWindSpeed)^2 so SailArea
-- and AirDensity are the real force terms; `hullMass` defaults to
-- SailReferenceMass for pure tests. Both outputs are capped by SailMaxAccel /
-- SailLateralMaxAccel and scale linearly to zero with trimScale (furled/reefed).
function ShipSailingController.computeSailAccel(
	windX, windY, windZ,
	velX, velY, velZ,
	forward, right,
	trimScale,
	controls,
	forwardSpeed,
	hullMass
)
	local c = controls or {}
	local vax = windX - velX
	local vay = windY - velY
	local vaz = windZ - velZ
	-- Horizontal apparent wind (forward/right are already flattened in XZ).
	local ahx = vax
	local ahz = vaz
	local horizSq = ahx * ahx + ahz * ahz
	if horizSq < 1e-6 then
		return 0, 0
	end
	local horizSpeed = math.sqrt(horizSq)
	local cosA = (ahx * forward.X + ahz * forward.Z) / horizSpeed
	cosA = math.clamp(cosA, -1, 1)

	local config = configCache
	local drivePolar = if config ~= nil then config.sailDriveEfficiency(cosA) else math.clamp(cosA + 0.6, 0.06, 1)
	local lateralPolar = if config ~= nil then config.sailLateralCoefficient(cosA) else 0.3
	local _ = vay -- wind Y is ignored by the horizontal sail polar

	local maxWind = math.max(num(c.SailMaxWindSpeed, ShipSailingController.SailMaxWindSpeed), 0)
	local effSpeed = math.min(horizSpeed, maxWind)
	local airDensity = math.max(num(c.AirDensity, 1.0), 0)
	local sailArea = math.max(num(c.SailArea, 0), 0)
	local driveCoeff = math.max(num(c.SailDragCoefficient, 0.10), 0)
	local lateralCoeff = math.max(num(c.SailLateralCoefficient, 0.10), 0)
	local mass = hullMass
	if not (type(mass) == "number" and mass == mass and mass > 0 and mass < math.huge) then
		mass = num(c.SailReferenceMass, 2200)
	end
	local massSafe = math.max(mass, 1e-3)
	local qAreaMass = 0.5 * airDensity * effSpeed * effSpeed * sailArea / massSafe
	local trim = math.clamp(num(trimScale, 0), 0, 1)
	local maxAccel = math.max(num(c.SailMaxAccel, ShipSailingController.DefaultSailMaxAccel), 0)

	local driveAccel = qAreaMass * driveCoeff * drivePolar * trim
	if driveAccel > maxAccel then
		driveAccel = maxAccel
	end
	-- Speed governor: bleed off excess forward speed above MaxForwardSpeed.
	local maxFwd = num(c.MaxForwardSpeed, ShipSailingController.DefaultMaxForwardSpeed)
	if forwardSpeed ~= nil and forwardSpeed > maxFwd then
		local excess = math.min((forwardSpeed - maxFwd) * num(c.ThrottleResponse, 2.2), maxAccel)
		driveAccel -= excess
	end

	local vaRight = ahx * right.X + ahz * right.Z
	local sideFrac = math.clamp(vaRight / horizSpeed, -1, 1)
	local lateralMax = math.max(num(c.SailLateralMaxAccel, ShipSailingController.DefaultSailLateralMaxAccel), 0)
	local lateralAccel = math.clamp(qAreaMass * lateralCoeff * lateralPolar * trim * sideFrac, -lateralMax, lateralMax)

	if driveAccel ~= driveAccel or lateralAccel ~= lateralAccel then
		return 0, 0
	end
	return driveAccel, lateralAccel
end

--- Effective sail-area scale from normalized helm sail trim (0..1) and reef
-- level (0..1; 1 = fully furled). Fully eased trim (0) or full reef yields 0.
function ShipSailingController.computeSailTrimScale(trimNorm, reefLevel, controls)
	local norm = math.clamp(num(trimNorm, 0), 0, 1)
	local reef = if type(reefLevel) == "number" and reefLevel == reefLevel then math.clamp(reefLevel, 0, 1) else 0
	if reef >= 1 or norm <= 1e-6 then
		return 0
	end
	local c = controls or (configCache and configCache.Controls) or {}
	local minScale = math.clamp(num(c.SailMinTrimScale, 0.22), 0, 1)
	local base = minScale + (1 - minScale) * norm
	return base * (1 - reef)
end

--- Keel lateral accel (signed along `right`) opposing lateral water-relative speed.
function ShipSailingController.computeKeelAccel(lateralSpeed, controls)
	local raw = controls.KeelLinearAccel * lateralSpeed + controls.KeelQuadraticAccel * lateralSpeed * math.abs(lateralSpeed)
	local clamped = math.clamp(raw, -controls.KeelMaxAccel, controls.KeelMaxAccel)
	local accel = -clamped
	if accel ~= accel then
		return 0
	end
	return accel
end

--- Rudder lateral accel (signed along `right`) at the stern reference.
-- Positive rudder input (+1 = turn starboard) pushes the stern to port.
function ShipSailingController.computeRudderAccel(rudderInput, forwardSpeed, controls)
	local u = forwardSpeed or 0
	local raw = controls.RudderAccel * (rudderInput or 0) * u * math.abs(u)
	local clamped = math.clamp(raw, -controls.RudderMaxAccel, controls.RudderMaxAccel)
	local accel = -clamped
	if accel ~= accel then
		return 0
	end
	return accel
end

local function horizontalUnit(v, fallback)
	if v == nil then
		return fallback
	end
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude < 1e-4 then
		return fallback
	end
	return f.Unit
end

--- Stability torque (world space) for the current up vector + angular velocity.
-- Righting = (up x +Y) * rightingGain * I * sin(tilt), damping = -rollPitchVel * gain * I,
-- capped to MaxTorqueAccel * I (or max(MaxTorqueAccel, CapsizeRecoveryAccel) * I when capsized).
-- Optional `forward`/`right` ship axes enable separate Roll*/Pitch* gains
-- (nil -> scalar RightingAccel/AngularDampingAccel) and provide a safe roll
-- axis when exactly inverted (up x +Y == 0). `inertia` defaults to `mass`.
function ShipSailingController.computeStabilityTorque(up, angVel, mass, stability, inertia, forward, right)
	local I = inertia or mass
	local yAxis = Vector3.new(0, 1, 0)
	local upY = math.clamp(up.Y, -1, 1)
	local thresholdRad = math.rad(stability.CapsizeThresholdDeg or 105)
	local capCos = math.cos(thresholdRad)
	local capsized = upY < capCos
	local fwd = horizontalUnit(forward, nil)
	local rgt = horizontalUnit(right, nil)
	local errAxis = up:Cross(yAxis)
	local errMag = errAxis.Magnitude
	local dir
	if errMag > 1e-4 then
		dir = errAxis / errMag
	else
		-- Fully inverted (or upright): the cross product is zero. Roll recovery
		-- about the vessel's horizontal forward axis when known so an exact
		-- 180 deg inversion still produces a restoring torque (world Z fallback).
		dir = fwd or Vector3.new(0, 0, 1)
	end
	local scalarRighting = num(stability.RightingAccel, 6.0)
	local scalarDamping = num(stability.AngularDampingAccel, 0.0)
	local rollRighting = num(stability.RollRightingAccel, scalarRighting)
	local pitchRighting = num(stability.PitchRightingAccel, scalarRighting)
	local rollDamping = num(stability.RollAngularDamping, scalarDamping)
	local pitchDamping = num(stability.PitchAngularDamping, scalarDamping)
	local capAccel = stability.MaxTorqueAccel
	if capsized then
		local recovery = math.clamp((-upY - capCos) / math.max(1 + capCos, 1e-3), 0, 1)
		local recoveryAccel = num(stability.CapsizeRecoveryAccel, scalarRighting)
		rollRighting = rollRighting + (recoveryAccel - rollRighting) * recovery
		pitchRighting = pitchRighting + (recoveryAccel - pitchRighting) * recovery
		capAccel = math.max(stability.MaxTorqueAccel, recoveryAccel)
	end
	-- Scale righting with sin(tilt) so small heel gets a gentle correction, but
	-- never vanish at exact 180 deg (sin=0): past 135 deg ramp toward full torque.
	local sinTilt = math.min(errMag, 1)
	if capsized then
		sinTilt = math.max(sinTilt, math.clamp(-upY, 0, 1))
	end
	-- Damp only roll/pitch angular velocity. Projecting out the local-up yaw
	-- component keeps rudder authority and cross-sea yaw free of the upright lock.
	local upUnit = if up.Magnitude > 1e-6 then up.Unit else yAxis
	local yawRateVec = upUnit * angVel:Dot(upUnit)
	local rollPitchVel = angVel - yawRateVec
	local torque
	if fwd ~= nil and rgt ~= nil then
		local rollDir = dir:Dot(fwd)
		local pitchDir = dir:Dot(rgt)
		local rightingVec = fwd * (rollDir * rollRighting) + rgt * (pitchDir * pitchRighting)
		local rollVel = rollPitchVel:Dot(fwd)
		local pitchVel = rollPitchVel:Dot(rgt)
		local dampingVec = fwd * (rollVel * rollDamping) + rgt * (pitchVel * pitchDamping)
		torque = rightingVec * (I * sinTilt) - dampingVec * I
	else
		torque = dir * (scalarRighting * I * sinTilt) - rollPitchVel * (scalarDamping * I)
		if capsized then
			torque = dir * (rollRighting * I * sinTilt) - rollPitchVel * (scalarDamping * I)
		end
	end
	local maxMag = capAccel * I
	local mag = torque.Magnitude
	if mag > maxMag and mag > 0 then
		torque = torque / mag * maxMag
	end
	if torque.X ~= torque.X or torque.Y ~= torque.Y or torque.Z ~= torque.Z then
		torque = Vector3.zero
	end
	return torque, capsized
end

--- Intro drive horizontal force: closed-loop velocity servo toward gate outward
-- direction at targetSpeed with lateral centering on CenterlineX.
function ShipSailingController.computeIntroForce(posX, velX, velZ, targetSpeed, gateLook, centerlineX, lateralGain, lateralMax, driveGain, maxAccel, mass)
	local lateral = math.clamp((centerlineX - posX) * lateralGain, -lateralMax, lateralMax)
	local targetVx = gateLook.X * targetSpeed + lateral
	local targetVz = gateLook.Z * targetSpeed
	local ax = (targetVx - velX) * driveGain
	local az = (targetVz - velZ) * driveGain
	local aMag = math.sqrt(ax * ax + az * az)
	if aMag > maxAccel and aMag > 0 then
		local s = maxAccel / aMag
		ax *= s
		az *= s
	end
	return Vector3.new(ax * mass, 0, az * mass)
end

-- Controller -------------------------------------------------------------------
function ShipSailingController.new(ship, opts)
	opts = opts or {}
	local self = setmetatable({}, ShipSailingController)
	self.ship = ship
	self.root = ship.root
	self.config = opts.config or requireSibling("ShipConfig")
	self.controls = self.config.Controls
	self.introCfg = self.config.Intro
	self.stability = self.config.Stability
	self.getWind = opts.getWind
	self.sampler = opts.sampler or requireShared("WaterSurfaceSampler")

	self.enabled = true
	self.introActive = false
	self.introSpeed = self.introCfg.IntroSpeed
	self.sailingEnabled = false
	self.curtainDragUntil = -1
	self._conn = nil
	self._destroyed = false
	self._publishAccum = 0
	self._debugFolder = nil
	self._debugFolderCheck = 0
	self._capsized = false
	self._lastImpact = nil
	self._keelScratch = {}
	self._rudderScratch = {}

	local inputDefaults = self.config.defaultInput()
	self.input = {
		Throttle = inputDefaults.Throttle,
		Rudder = inputDefaults.Rudder,
		SailTrim = inputDefaults.SailTrim,
		Brake = inputDefaults.Brake,
	}
	self.smooth = {
		throttle = 0,
		rudder = 0,
		sailTrim = 0,
		brake = 0,
	}

	local refs = ship.refs or {}
	local root = self.root
	local function getAttachment(name, refKey)
		local att = refs[refKey or name]
		if att == nil and root ~= nil then
			att = root:FindFirstChild(name)
		end
		return att
	end
	self.thrustRef = getAttachment("ThrustAttachment")
	self.sailRef = getAttachment("SailForceReference")
	self.keelRef = getAttachment("KeelForceReference")
	self.rudderRef = getAttachment("RudderForceReference")

	local function makeForce(name, attachment)
		local vf = Instance.new("VectorForce")
		vf.Name = name
		vf.Attachment0 = attachment
		vf.ApplyAtCenterOfMass = false
		vf.RelativeTo = Enum.ActuatorRelativeTo.World
		vf.Force = Vector3.zero
		vf.Parent = root
		return vf
	end
	self.introDriveForce = makeForce("IntroDriveForce", self.thrustRef)
	self.sailForce = makeForce("SailForce", self.sailRef)
	self.keelForce = makeForce("KeelForce", self.keelRef)
	self.rudderForce = makeForce("RudderForce", self.rudderRef)

	local torqueAtt = root:FindFirstChild("StabilityAttachment")
	if torqueAtt == nil then
		torqueAtt = Instance.new("Attachment")
		torqueAtt.Name = "StabilityAttachment"
		torqueAtt.Position = Vector3.zero
		torqueAtt.Parent = root
	end
	self.stabilityTorque = Instance.new("Torque")
	self.stabilityTorque.Name = "StabilityTorque"
	self.stabilityTorque.Attachment0 = torqueAtt
	self.stabilityTorque.RelativeTo = Enum.ActuatorRelativeTo.World
	self.stabilityTorque.Torque = Vector3.zero
	self.stabilityTorque.Parent = root

	local yawAtt = root:FindFirstChild("YawAssistAttachment")
	if yawAtt == nil then
		yawAtt = Instance.new("Attachment")
		yawAtt.Name = "YawAssistAttachment"
		yawAtt.Position = Vector3.zero
		yawAtt.Parent = root
	end
	self.yawAssistTorque = Instance.new("Torque")
	self.yawAssistTorque.Name = "YawAssistTorque"
	self.yawAssistTorque.Attachment0 = yawAtt
	self.yawAssistTorque.RelativeTo = Enum.ActuatorRelativeTo.World
	self.yawAssistTorque.Torque = Vector3.zero
	self.yawAssistTorque.Parent = root

	self.stats = {
		driveMode = "Disabled",
		speed = 0,
		speedThroughWater = 0,
		heading = 0,
		heelDeg = 0,
		pitchDeg = 0,
		capsizeRisk = 0,
		capsized = false,
		sailForce = Vector3.zero,
		rudderForce = Vector3.zero,
		keelForce = Vector3.zero,
		introDrive = Vector3.zero,
		throttle = 0,
		rudder = 0,
		sailTrim = 0,
		brake = 0,
		curtainDrag = false,
		wind = Vector3.zero,
		waterForwardSpeed = 0,
		yawAssistTorque = Vector3.zero,
	}
	return self
end

function ShipSailingController:_zeroActuators()
	if self.introDriveForce ~= nil then self.introDriveForce.Force = Vector3.zero end
	if self.sailForce ~= nil then self.sailForce.Force = Vector3.zero end
	if self.keelForce ~= nil then self.keelForce.Force = Vector3.zero end
	if self.rudderForce ~= nil then self.rudderForce.Force = Vector3.zero end
	if self.stabilityTorque ~= nil then self.stabilityTorque.Torque = Vector3.zero end
	if self.yawAssistTorque ~= nil then self.yawAssistTorque.Torque = Vector3.zero end
end

function ShipSailingController:_getDebugFolder(ws)
	local now = os.clock()
	if self._debugFolder ~= nil and self._debugFolder.Parent ~= nil then
		return self._debugFolder
	end
	if self._debugFolder == nil or now - self._debugFolderCheck > 1.0 then
		self._debugFolderCheck = now
		local folder = ws:FindFirstChild("PoolDebug")
		if folder == nil then
			folder = Instance.new("Folder")
			folder.Name = "PoolDebug"
			folder.Parent = ws
		end
		self._debugFolder = folder
	end
	return self._debugFolder
end

function ShipSailingController:start()
	if self._destroyed or self._conn ~= nil then
		return
	end
	local RunService = game:GetService("RunService")
	self._conn = RunService.PreSimulation:Connect(function(dt)
		self:_step(dt)
	end)
end

function ShipSailingController:stop()
	if self._conn ~= nil then
		self._conn:Disconnect()
		self._conn = nil
	end
	self:_zeroActuators()
end

function ShipSailingController:destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self:stop()
	for _, inst in ipairs({ self.introDriveForce, self.sailForce, self.keelForce, self.rudderForce, self.stabilityTorque, self.yawAssistTorque }) do
		if inst ~= nil then
			pcall(function()
				inst:Destroy()
			end)
		end
	end
end

function ShipSailingController:setEnabled(enabled)
	self.enabled = enabled == true
	if not self.enabled then
		self:_zeroActuators()
	end
end

function ShipSailingController:setIntroDrive(active, speed)
	self.introActive = active == true
	if type(speed) == "number" and speed == speed and speed > 0 then
		self.introSpeed = speed
	end
	if not self.introActive then
		self.introDriveForce.Force = Vector3.zero
	end
end

function ShipSailingController:setSailingEnabled(enabled)
	self.sailingEnabled = enabled == true
	if not self.sailingEnabled then
		self.sailForce.Force = Vector3.zero
	end
end

function ShipSailingController:setCurtainDrag(active)
	if active then
		self.curtainDragUntil = os.clock() + (self.introCfg.CurtainDragDuration or 0.4)
	else
		self.curtainDragUntil = -1
	end
end

function ShipSailingController:applyHelmInput(input)
	if type(input) ~= "table" then
		return
	end
	local limits = { Throttle = 1, Rudder = 1, SailTrim = 1 }
	for key, lim in pairs(limits) do
		local v = input[key]
		if type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge then
			self.input[key] = math.clamp(v, -lim, lim)
		end
	end
	local brake = input.Brake
	if type(brake) == "number" and brake == brake and brake ~= math.huge and brake ~= -math.huge then
		self.input.Brake = math.clamp(brake, 0, 1)
	end
end

function ShipSailingController:clearHelmInput()
	local defaults = self.config.defaultInput()
	self.input.Throttle = defaults.Throttle
	self.input.Rudder = defaults.Rudder
	self.input.SailTrim = defaults.SailTrim
	self.input.Brake = defaults.Brake
end

function ShipSailingController:getStats()
	return self.stats
end

local function toWindVector(v)
	if v == nil then
		return nil
	end
	local x, y, z
	if type(v) == "table" then
		x, y, z = v.X, v.Y, v.Z
	else
		local ok, vx, vy, vz = pcall(function()
			return v.X, v.Y, v.Z
		end)
		if not ok then
			return nil
		end
		x, y, z = vx, vy, vz
	end
	if type(x) ~= "number" then
		return nil
	end
	if x ~= x or (type(y) == "number" and y ~= y) or (type(z) == "number" and z ~= z) then
		return Vector3.zero
	end
	return Vector3.new(x, if type(y) == "number" then y else 0, if type(z) == "number" then z else 0)
end

function ShipSailingController:_resolveWind(ws)
	-- Supply-order: explicit getWind (may legitimately return zero) > existing
	-- Workspace.GlobalWind (zero is preserved) > GlobalWind attribute > config
	-- default only when no wind source exists at all.
	if self.getWind ~= nil then
		local ok, w = pcall(self.getWind)
		if ok then
			local vec = toWindVector(w)
			if vec ~= nil then
				return vec
			end
		end
	end
	local okGw, gw = pcall(function()
		return ws.GlobalWind
	end)
	if okGw and gw ~= nil then
		local vec = toWindVector(gw)
		if vec ~= nil then
			return vec
		end
	end
	local okAttr, attrWind = pcall(function()
		return ws:GetAttribute("GlobalWind")
	end)
	if okAttr and attrWind ~= nil then
		local vec = toWindVector(attrWind)
		if vec ~= nil then
			return vec
		end
	end
	local d = self.controls.SailDefaultWind
	return Vector3.new(d.X or 22, d.Y or 0, d.Z or -10)
end

function ShipSailingController:_step(dt)
	local root = self.root
	if root == nil or root.Parent == nil then
		return
	end
	if not self.enabled then
		return
	end
	local ws = workspace
	if ws == nil then
		return
	end
	dt = if type(dt) == "number" and dt > 0 and dt < 0.25 then dt else 1 / 60
	local cf = root.CFrame
	local pos = cf.Position
	local linVel = root.AssemblyLinearVelocity
	local angVel = root.AssemblyAngularVelocity
	local okMass, assemblyMass = pcall(function()
		return root.AssemblyMass
	end)
	local mass = if okMass and type(assemblyMass) == "number" and assemblyMass > 0 then assemblyMass else 1

	local controls = self.controls
	local forward = flatten(cf.LookVector, Vector3.new(0, 0, -1))
	local right = flatten(cf.RightVector, Vector3.new(1, 0, 0))
	local up = cf.UpVector

	-- Water current velocity (WaterSurfaceSampler).
	local current = Vector3.zero
	if self.sampler ~= nil and type(self.sampler.getCurrentVelocity) == "function" then
		local okCur, cur = pcall(self.sampler.getCurrentVelocity)
		if okCur and typeof(cur) == "Vector3" then
			current = cur
		end
	end

	-- Smooth helm inputs.
	local smooth = self.smooth
	local throttleResponse = num(controls.ThrottleResponse, 2.2)
	smooth.throttle = approach(smooth.throttle, self.input.Throttle, throttleResponse, dt)
	smooth.rudder = approach(smooth.rudder, self.input.Rudder, num(controls.RudderResponse, 3.2), dt)
	smooth.sailTrim = approach(smooth.sailTrim, self.input.SailTrim, num(controls.SailTrimResponse, 1.8), dt)
	smooth.brake = approach(smooth.brake, self.input.Brake, throttleResponse, dt)

	-- Water-relative forward speed at the root (used by governor + yaw assist).
	local waterForwardSpeed = ShipSailingController.computeForwardSpeed(
		linVel.X, linVel.Z, current.X, current.Z, forward.X, forward.Z
	)

	local mode
	if self.introActive then
		mode = "Intro"
	elseif self.sailingEnabled then
		mode = "Sailing"
	else
		mode = "Disabled"
	end
	local active = mode ~= "Disabled"

	-- 1. Intro drive -----------------------------------------------------------
	local introForceVec = Vector3.zero
	if mode == "Intro" then
		local gate = self.introCfg.GateLook
		local gateLook = Vector3.new(gate.X or 0, 0, gate.Z or -1)
		if gateLook.Magnitude < 1e-4 then
			gateLook = Vector3.new(0, 0, -1)
		else
			gateLook = gateLook.Unit
		end
		introForceVec = ShipSailingController.computeIntroForce(
			pos.X, linVel.X, linVel.Z,
			self.introSpeed, gateLook,
			self.introCfg.CenterlineX,
			self.introCfg.LateralCorrectionGain,
			self.introCfg.LateralCorrectionMax,
			self.introCfg.DriveAccelGain,
			self.introCfg.MaxIntroAccel,
			mass
		)
	end
	if self.introDriveForce ~= nil then
		self.introDriveForce.Force = introForceVec
	end

	-- 2. Sail force (+ aux motor, brake, curtain drag) ---------------------------
	local wind = self:_resolveWind(ws)
	local sailForceVec = Vector3.zero
	local sailRef = self.sailRef
	if mode == "Sailing" and sailRef ~= nil then
		local sailPos = sailRef.WorldPosition
		local vSail = root:GetVelocityAtPosition(sailPos) - current
		local stationTrim = math.clamp(tonumber(root:GetAttribute("StationSailTrim")) or 0, -1, 1)
		local sailRefit = math.clamp(math.floor(tonumber(root:GetAttribute("Refit_SailLevel")) or 0), 0, 3)
		local trimNorm = math.clamp((controls.SailDefaultTrim or 0.35) + smooth.sailTrim + stationTrim * 0.5 + sailRefit * 0.03, 0, 1)
		local reefLevel = math.clamp(tonumber(root:GetAttribute(controls.SailReefAttribute or "ReefLevel")) or 0, 0, 1)
		if root:GetAttribute(controls.SailFurledAttribute or "SailFurled") == true then
			reefLevel = 1
		end
		local trimScale = ShipSailingController.computeSailTrimScale(trimNorm, reefLevel, controls)
		local forwardSpeed = vSail.X * forward.X + vSail.Z * forward.Z
		local driveAccel, latAccel = ShipSailingController.computeSailAccel(
			wind.X, wind.Y, wind.Z,
			vSail.X, vSail.Y, vSail.Z,
			forward, right, trimScale, controls, forwardSpeed, mass
		)
		local accelVec = forward * driveAccel + right * latAccel

		if math.abs(smooth.throttle) > 1e-4 then
			local motorAccel = ShipSailingController.computeAuxMotorAccel(smooth.throttle, controls)
			if motorAccel ~= 0 then
				accelVec += forward * motorAccel
			end
		end

		if smooth.brake > 1e-4 then
			local vRel = linVel - current
			local vh = Vector3.new(vRel.X, 0, vRel.Z)
			local sp = vh.Magnitude
			if sp > 0.05 then
				accelVec -= vh / sp * (smooth.brake * num(controls.BrakeDecel, 3.2))
			end
		end

		-- Bidirectional water-relative speed governor: block positive forward
		-- force above MaxForwardSpeed and negative forward force below
		-- -MaxReverseSpeed (sail, motor and brake combined).
		local fwdAccel = accelVec.X * forward.X + accelVec.Z * forward.Z
		local governedFwdAccel = ShipSailingController.computeSpeedGovernor(fwdAccel, waterForwardSpeed, controls)
		if governedFwdAccel ~= fwdAccel then
			accelVec -= forward * (fwdAccel - governedFwdAccel)
		end

		sailForceVec = accelVec * mass
	end

	-- Curtain drag (short transient after the bow enters the waterfall).
	local curtainActive = os.clock() < self.curtainDragUntil
	if curtainActive then
		local vRel = linVel - current
		local vh = Vector3.new(vRel.X, 0, vRel.Z)
		local sp = vh.Magnitude
		if sp > 0.05 then
			local mag = self.introCfg.CurtainDragAccel or 1.2
			sailForceVec -= vh / sp * (mag * mass)
		end
	end
	if root:GetAttribute("TT_Moored") == true then
		-- Docked/debrief: zero all propulsion and hold the hull in place even
		-- if the anchor state is dragging in storm weather.
		sailForceVec = Vector3.zero
		local vRel = linVel - current
		local vh = Vector3.new(vRel.X, 0, vRel.Z)
		local sp = vh.Magnitude
		if sp > 0.05 then
			local mooredDecel = math.min(sp * 6.0, 14.0)
			sailForceVec -= vh / sp * (mooredDecel * mass)
		end
	elseif root:GetAttribute("TT_AnchorHolding") == true then
		local vRel = linVel - current
		local vh = Vector3.new(vRel.X, 0, vRel.Z)
		local sp = vh.Magnitude
		if sp > 0.05 then
			local anchorDecel = math.min(sp * 2.4, 6.0)
			sailForceVec -= vh / sp * (anchorDecel * mass)
		end
	end
	if self.sailForce ~= nil then
		self.sailForce.Force = sailForceVec
	end

	-- 3. Keel / rudder / stability ------------------------------------------------
	local keelForceVec = Vector3.zero
	local rudderForceVec = Vector3.zero
	-- Local water-relative flow at the keel/rudder reference points. Each sample
	-- uses the same raw shared server clock (never pre-scaled), with current as
	-- the safe fallback when the sampler/wave set is unavailable.
	-- Shared sample time note: buoyancy takes its own raw GetServerTimeNow() per
	-- step; both are identical raw clock domains and timeScale is applied once in
	-- WaterSurfaceSampler/OceanWaves. A shared per-step timestamp can be passed
	-- in later without changing the sampler contract.
	local sharedNow = nil
	pcall(function()
		sharedNow = ws:GetServerTimeNow()
	end)
	local function localWaterRelative(ref: BasePart, scratch: any): Vector3
		local worldPos = ref.WorldPosition
		local hullVel = root:GetVelocityAtPosition(worldPos)
		if self.sampler ~= nil and type(self.sampler.sample) == "function" and sharedNow ~= nil then
			local ok, sample = pcall(self.sampler.sample, worldPos, sharedNow, scratch)
			if ok and type(sample) == "table" and sample.Valid ~= false then
				local wv = sample.Velocity
				if typeof(wv) == "Vector3" then
					return hullVel - wv
				end
			end
		end
		return hullVel - current
	end
	if active then
		local keelRef = self.keelRef
		if keelRef ~= nil then
			local vKeel = localWaterRelative(keelRef, self._keelScratch)
			local lat = vKeel.X * right.X + vKeel.Z * right.Z
			local keelAccel = ShipSailingController.computeKeelAccel(lat, controls)
			keelForceVec = right * (keelAccel * mass)
		end
		local rudderRef = self.rudderRef
		if rudderRef ~= nil then
			local vRudder = localWaterRelative(rudderRef, self._rudderScratch)
			local u = vRudder.X * forward.X + vRudder.Z * forward.Z
			local rudderAccel = ShipSailingController.computeRudderAccel(smooth.rudder, u, controls)
			rudderForceVec = right * (rudderAccel * mass)
		end
	end
	if self.keelForce ~= nil then
		self.keelForce.Force = keelForceVec
	end
	if self.rudderForce ~= nil then
		self.rudderForce.Force = rudderForceVec
	end

	-- Stability torque: compute the desired angular acceleration (mass = 1 gives
	-- rad/s^2 directly with the existing MaxTorqueAccel cap) and convert it to a
	-- torque with the real rigid-body inertia of the mass-carrying ShipRoot
	-- (mass is concentrated in the root; welded visuals are Massless). Roll has a
	-- much smaller inertia than pitch, so a single scalar inertia whipsaws roll.
	local alpha, capsizedNow = ShipSailingController.computeStabilityTorque(up, angVel, 1, self.stability, nil, forward, right)
	local torque = Vector3.zero
	local inertiaX, inertiaY, inertiaZ = mass, mass, mass
	local rootSize = root.Size
	if rootSize ~= nil and rootSize.X > 0 and rootSize.Y > 0 and rootSize.Z > 0 then
		inertiaX = mass * (rootSize.Y * rootSize.Y + rootSize.Z * rootSize.Z) / 12
		inertiaY = mass * (rootSize.X * rootSize.X + rootSize.Z * rootSize.Z) / 12
		inertiaZ = mass * (rootSize.X * rootSize.X + rootSize.Y * rootSize.Y) / 12
		local localAlpha = cf:VectorToObjectSpace(alpha)
		torque = cf:VectorToWorldSpace(Vector3.new(localAlpha.X * inertiaX, localAlpha.Y * inertiaY, localAlpha.Z * inertiaZ))
	else
		torque = alpha * mass
	end
	if capsizedNow and not self._capsized then
		self._capsized = true
	elseif not capsizedNow and up.Y > math.cos(math.rad(self.stability.CapsizeExitDeg or 45)) then
		self._capsized = false
	end
	if self.stabilityTorque ~= nil then
		self.stabilityTorque.Torque = torque
	end

	-- Low-speed yaw assist: separate capped torque (independent of the rudder
	-- force), authority from water-relative forward speed, reverses astern.
	local yawAssistTorqueVec = Vector3.zero
	if mode == "Sailing" then
		local yawAssistAlpha = ShipSailingController.computeYawAssist(smooth.rudder, waterForwardSpeed, controls)
		if yawAssistAlpha ~= 0 then
			yawAssistTorqueVec = cf:VectorToWorldSpace(Vector3.new(0, yawAssistAlpha * inertiaY, 0))
		end
	end
	if self.yawAssistTorque ~= nil then
		self.yawAssistTorque.Torque = yawAssistTorqueVec
	end

	-- Stats ------------------------------------------------------------------
	local vRelCoM = linVel - current
	local speedThroughWater = math.sqrt(vRelCoM.X * vRelCoM.X + vRelCoM.Z * vRelCoM.Z)
	local heelDeg = math.deg(math.atan2(Vector3.new(0, 1, 0):Dot(cf.RightVector), up.Y))
	local pitchDeg = math.deg(math.asin(math.clamp(cf.LookVector.Y, -1, 1)))
	local tiltDeg = math.deg(math.acos(math.clamp(up.Y, -1, 1)))
	local warnDeg = self.stability.HeelWarnDeg or 16
	local capDeg = self.stability.CapsizeThresholdDeg or 105
	local capsizeRisk = math.clamp((tiltDeg - warnDeg) / math.max(capDeg - warnDeg, 1), 0, 1)

	local stats = self.stats
	stats.driveMode = mode
	stats.speed = linVel.Magnitude
	stats.speedThroughWater = speedThroughWater
	stats.heading = math.deg(math.atan2(forward.X, -forward.Z))
	stats.heelDeg = heelDeg
	stats.pitchDeg = pitchDeg
	stats.capsizeRisk = capsizeRisk
	stats.capsized = self._capsized
	stats.sailForce = sailForceVec
	stats.rudderForce = rudderForceVec
	stats.keelForce = keelForceVec
	stats.introDrive = introForceVec
	stats.throttle = smooth.throttle
	stats.rudder = smooth.rudder
	stats.sailTrim = smooth.sailTrim
	stats.brake = smooth.brake
	stats.curtainDrag = curtainActive
	stats.wind = wind
	stats.waterForwardSpeed = waterForwardSpeed
	stats.yawAssistTorque = yawAssistTorqueVec

	self._publishAccum += dt
	if self._publishAccum >= (self.config.Buoyancy.StatsPublishInterval or 0.1) then
		self._publishAccum = 0
		local folder = self:_getDebugFolder(ws)
		if folder ~= nil then
			folder:SetAttribute("ShipDriveMode", mode)
			folder:SetAttribute("ShipSpeed", stats.speed)
			folder:SetAttribute("ShipSpeedThroughWater", stats.speedThroughWater)
			folder:SetAttribute("ShipHeading", stats.heading)
			folder:SetAttribute("ShipHeelDeg", stats.heelDeg)
			folder:SetAttribute("ShipPitchDeg", stats.pitchDeg)
			folder:SetAttribute("ShipCapsizeRisk", stats.capsizeRisk)
			folder:SetAttribute("ShipSailForce", stats.sailForce)
			folder:SetAttribute("ShipRudderForce", stats.rudderForce)
			folder:SetAttribute("ShipKeelForce", stats.keelForce)
			folder:SetAttribute("ShipIntroDrive", stats.introDrive)
			folder:SetAttribute("ShipThrottle", stats.throttle)
			folder:SetAttribute("ShipRudder", stats.rudder)
			folder:SetAttribute("ShipSailTrim", stats.sailTrim)
			folder:SetAttribute("ShipBrake", stats.brake)
			folder:SetAttribute("ShipWaterForwardSpeed", stats.waterForwardSpeed)
			folder:SetAttribute("ShipYawAssistTorque", stats.yawAssistTorque)
		end
	end
end

return ShipSailingController
