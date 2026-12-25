--!strict
--[[
OceanOpticsMath - pure Vector3/CFrame math for water reflections, Fresnel
sparkle and planar reflection-camera mirroring. No services or instances are
touched so the same module runs on the client and in Lune tests.

Physical constants use air n = 1.0 and water n = 1.333. F0 is the normal-
incidence Fresnel reflectance for an air/water interface:
  F0 = ((n_water - n_air) / (n_water + n_air))^2  ~= 0.02037

API:
  AIR_IOR, WATER_IOR, F0
  fresnelSchlick(cosTheta)                           -> 0..1 reflectance
  reflectDirection(incident, normal)                 -> reflected direction
  reflectPoint(point, planePoint, planeNormal)       -> mirrored point
  halfVector(viewDir, lightDir)                      -> unit half vector
  specularLobe(normal, viewDir, lightDir, roughness) -> Blinn-Phong lobe 0..1
  glitterWeight(normal, viewDir, lightDir, roughness, lightIntensity)
                                                     -> 0..1 highlight weight
  mirroredCameraCFrame(sourceCF, planePoint, planeNormal)
                                                     -> proper mirrored CFrame
  smoothHighlight(previous, current, dt, response)   -> temporal filter

All functions finite-guard their inputs: zero-length normals, NaN vectors,
degenerate planes and negative time steps produce a finite fallback instead of
propagating NaN into lighting or the camera.
]]

local OceanOpticsMath = {}

local AIR_IOR = 1.0
local WATER_IOR = 1.333
local F0 = ((WATER_IOR - AIR_IOR) / (WATER_IOR + AIR_IOR)) ^ 2

OceanOpticsMath.AIR_IOR = AIR_IOR
OceanOpticsMath.WATER_IOR = WATER_IOR
OceanOpticsMath.F0 = F0

local MIN_ROUGHNESS = 0.02
local MAX_ROUGHNESS = 1.0
local MAX_SHININESS = 4096.0
local EPSILON = 1.0e-9

OceanOpticsMath.MIN_ROUGHNESS = MIN_ROUGHNESS

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function finiteNumber(value: any, fallback: number): number
	if isFiniteNumber(value) then
		return value
	end
	return fallback
end

local function clamp(value: number, lower: number, upper: number): number
	if value < lower then
		return lower
	elseif value > upper then
		return upper
	end
	return value
end

local function isFiniteVector3(value: any): boolean
	return typeof(value) == "Vector3"
		and isFiniteNumber(value.X)
		and isFiniteNumber(value.Y)
		and isFiniteNumber(value.Z)
end

local function zeroVector(): Vector3
	return Vector3.new(0, 0, 0)
end

local function upVector(): Vector3
	return Vector3.new(0, 1, 0)
end

local function sanitizeVector(value: any, fallback: Vector3): Vector3
	if isFiniteVector3(value) then
		return value
	end
	return fallback
end

local function normalizeOrNil(value: any): Vector3?
	if not isFiniteVector3(value) then
		return nil
	end
	local magnitude = value.Magnitude
	if not isFiniteNumber(magnitude) or magnitude <= EPSILON then
		return nil
	end
	return value / magnitude
end

-- Schlick approximation. cosTheta = dot(N, V) is clamped to [0, 1]; grazing
-- angles (cos <= 0) approach total reflection at 1.0.
function OceanOpticsMath.fresnelSchlick(cosTheta: number): number
	if not isFiniteNumber(cosTheta) then
		return F0
	end
	local c = clamp(cosTheta, 0.0, 1.0)
	local oneMinus = 1.0 - c
	local oneMinus2 = oneMinus * oneMinus
	local oneMinus5 = oneMinus2 * oneMinus2 * oneMinus
	local value = F0 + (1.0 - F0) * oneMinus5
	if not isFiniteNumber(value) then
		return F0
	end
	return clamp(value, 0.0, 1.0)
end

-- Reflect a direction across a plane normal:
--   r = incident - 2 * (incident . normal) * normal
-- Incident magnitude is preserved. The plane normal is normalized internally;
-- a zero normal is a no-op and returns the incident direction unchanged.
function OceanOpticsMath.reflectDirection(incident: Vector3, normal: Vector3): Vector3
	if not isFiniteVector3(incident) then
		return zeroVector()
	end
	if incident.Magnitude <= EPSILON then
		return zeroVector()
	end
	local unitNormal = normalizeOrNil(normal)
	if unitNormal == nil then
		return incident
	end
	local projected = incident:Dot(unitNormal)
	local result = incident - unitNormal * (2.0 * projected)
	if not isFiniteVector3(result) then
		return zeroVector()
	end
	return result
end

-- Mirror a world point across the plane through planePoint with planeNormal.
function OceanOpticsMath.reflectPoint(point: Vector3, planePoint: Vector3, planeNormal: Vector3): Vector3
	if not isFiniteVector3(point) then
		return if isFiniteVector3(planePoint) then planePoint else zeroVector()
	end
	if not isFiniteVector3(planePoint) then
		return point
	end
	local unitNormal = normalizeOrNil(planeNormal)
	if unitNormal == nil then
		return point
	end
	local relative = point - planePoint
	local distance = relative:Dot(unitNormal)
	local result = point - unitNormal * (2.0 * distance)
	if not isFiniteVector3(result) then
		return point
	end
	return result
end

-- Unit vector halfway between view and light directions. Opposite directions
-- have no half vector and return zero.
function OceanOpticsMath.halfVector(viewDir: Vector3, lightDir: Vector3): Vector3
	local view = normalizeOrNil(viewDir)
	local light = normalizeOrNil(lightDir)
	if view == nil or light == nil then
		return zeroVector()
	end
	local sum = view + light
	local magnitude = sum.Magnitude
	if not isFiniteNumber(magnitude) or magnitude <= EPSILON then
		return zeroVector()
	end
	return sum / magnitude
end

-- Blinn-Phong specular lobe in [0, 1]. Roughness follows the usual perceptual
-- parameterisation: alpha = roughness^2 and exponent = 2/alpha^2 - 2, so
-- smooth water produces a tight lobe and rough water spreads highlights.
-- This returns the pure half-vector lobe; light incidence is applied by
-- glitterWeight.
function OceanOpticsMath.specularLobe(
	normal: Vector3,
	viewDir: Vector3,
	lightDir: Vector3,
	roughness: number
): number
	local n = normalizeOrNil(normal)
	local v = normalizeOrNil(viewDir)
	local l = normalizeOrNil(lightDir)
	if n == nil or v == nil or l == nil then
		return 0.0
	end
	local half = OceanOpticsMath.halfVector(v, l)
	if half.Magnitude <= EPSILON then
		return 0.0
	end
	local ndh = clamp(n:Dot(half), 0.0, 1.0)
	if ndh <= 0.0 then
		return 0.0
	end

	local r = clamp(finiteNumber(roughness, 0.5), MIN_ROUGHNESS, MAX_ROUGHNESS)
	local alpha = r * r
	local exponent = (2.0 / (alpha * alpha)) - 2.0
	if not isFiniteNumber(exponent) or exponent < 1.0 then
		exponent = 1.0
	elseif exponent > MAX_SHININESS then
		exponent = MAX_SHININESS
	end

	local lobe = ndh ^ exponent
	if not isFiniteNumber(lobe) then
		return 0.0
	end
	return clamp(lobe, 0.0, 1.0)
end

-- Highlight weight for glints/glitter. Combines the pure specular lobe,
-- light incidence (N.L), a normal-incidence floor (0.35) with a modest Schlick
-- grazing boost, and light intensity. Always returns a finite value in [0, 1];
-- extreme intensity simply saturates to 1.
function OceanOpticsMath.glitterWeight(
	normal: Vector3,
	viewDir: Vector3,
	lightDir: Vector3,
	roughness: number,
	lightIntensity: number?
): number
	local n = normalizeOrNil(normal)
	local v = normalizeOrNil(viewDir)
	local l = normalizeOrNil(lightDir)
	if n == nil or v == nil or l == nil then
		return 0.0
	end

	local intensity = 1.0
	if lightIntensity ~= nil then
		if not isFiniteNumber(lightIntensity) then
			return 0.0
		end
		intensity = clamp(lightIntensity, 0.0, 1.0e6)
	end
	if intensity <= 0.0 then
		return 0.0
	end

	local lobe = OceanOpticsMath.specularLobe(n, v, l, roughness)
	if lobe <= 0.0 then
		return 0.0
	end
	local ndl = clamp(n:Dot(l), 0.0, 1.0)
	if ndl <= 0.0 then
		return 0.0
	end
	local ndv = clamp(n:Dot(v), 0.0, 1.0)
	if ndv <= 0.0 then
		return 0.0
	end
	local fresnel = OceanOpticsMath.fresnelSchlick(ndv)
	local weight = lobe * ndl * (0.35 + 0.65 * fresnel) * intensity
	if not isFiniteNumber(weight) then
		return 0.0
	end
	return clamp(weight, 0.0, 1.0)
end

local function isFiniteCFrame(value: any): boolean
	if typeof(value) ~= "CFrame" then
		return false
	end
	if not (isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)) then
		return false
	end
	return isFiniteVector3(value.RightVector)
		and isFiniteVector3(value.UpVector)
		and isFiniteVector3(value.LookVector)
end

local function identityCFrame(): CFrame
	return CFrame.new()
end

-- Build the planar reflection camera for a mirror plane. The camera position,
-- look direction and up direction are all reflected across the plane. Because
-- a reflection is improper, the resulting proper CFrame has a mirrored right
-- axis; this is the standard camera used to render planar reflections.
-- Degenerate planes return the source camera unchanged so callers never receive
-- a NaN CFrame.
function OceanOpticsMath.mirroredCameraCFrame(sourceCF: CFrame, planePoint: Vector3, planeNormal: Vector3): CFrame
	if not isFiniteCFrame(sourceCF) then
		return identityCFrame()
	end
	if not isFiniteVector3(planePoint) then
		return sourceCF
	end
	local unitNormal = normalizeOrNil(planeNormal)
	if unitNormal == nil then
		return sourceCF
	end

	local position = OceanOpticsMath.reflectPoint(sourceCF.Position, planePoint, unitNormal)
	local look = OceanOpticsMath.reflectDirection(sourceCF.LookVector, unitNormal)
	local up = OceanOpticsMath.reflectDirection(sourceCF.UpVector, unitNormal)

	local lookMagnitude = look.Magnitude
	if not isFiniteNumber(lookMagnitude) or lookMagnitude <= EPSILON then
		return sourceCF
	end
	look = look / lookMagnitude

	-- Make the up vector strictly perpendicular to look before CFrame.lookAt.
	-- For a valid source CFrame reflection preserves orthogonality, but guard
	-- malformed CFrames too.
	local projectedUp = up - look * up:Dot(look)
	local upMagnitude = projectedUp.Magnitude
	if not isFiniteNumber(upMagnitude) or upMagnitude <= EPSILON then
		local axis = if math.abs(look.X) < 0.9 then Vector3.new(1, 0, 0) else Vector3.new(0, 0, 1)
		projectedUp = axis - look * axis:Dot(look)
		upMagnitude = projectedUp.Magnitude
		if not isFiniteNumber(upMagnitude) or upMagnitude <= EPSILON then
			projectedUp = upVector()
			upMagnitude = 1.0
		end
	end
	projectedUp = projectedUp / upMagnitude

	local result = CFrame.lookAt(position, position + look, projectedUp)
	if not isFiniteCFrame(result) then
		return sourceCF
	end
	return result
end

-- Anti-flicker temporal filter. Works for scalar highlight intensities and
-- Vector3 highlight colours. `response` is a time constant in seconds:
-- larger values smooth more, zero/negative values snap to current, and
-- non-finite current values hold the previous value. dt <= 0 holds previous.
function OceanOpticsMath.smoothHighlight(previous: any, current: any, dt: number, response: number): any
	local currentIsVector = typeof(current) == "Vector3"
	if currentIsVector then
		local currentVector = current
		if not isFiniteVector3(currentVector) then
			if isFiniteVector3(previous) then
				return previous
			end
			return zeroVector()
		end
		local previousVector = if isFiniteVector3(previous) then previous else currentVector
		if response == math.huge then
			return previousVector
		end
		local step = if dt == math.huge then math.huge else finiteNumber(dt, 0.0)
		if step <= 0.0 then
			return previousVector
		end
		local tau = finiteNumber(response, 0.0)
		if tau <= EPSILON then
			return currentVector
		end
		local alpha = if step == math.huge then 1.0 else 1.0 - math.exp(-step / tau)
		if not isFiniteNumber(alpha) then
			alpha = 1.0
		end
		alpha = clamp(alpha, 0.0, 1.0)
		local result = previousVector:Lerp(currentVector, alpha)
		if not isFiniteVector3(result) then
			return currentVector
		end
		return result
	end

	if not isFiniteNumber(current) then
		return if isFiniteNumber(previous) then previous else 0.0
	end
	local previousNumber = if isFiniteNumber(previous) then previous else current
	if response == math.huge then
		return previousNumber
	end
	local step = if dt == math.huge then math.huge else finiteNumber(dt, 0.0)
	if step <= 0.0 then
		return previousNumber
	end
	local tau = finiteNumber(response, 0.0)
	if tau <= EPSILON then
		return current
	end
	local alpha = if step == math.huge then 1.0 else 1.0 - math.exp(-step / tau)
	if not isFiniteNumber(alpha) then
		alpha = 1.0
	end
	alpha = clamp(alpha, 0.0, 1.0)
	local result = previousNumber + (current - previousNumber) * alpha
	if not isFiniteNumber(result) then
		return current
	end
	return result
end

return OceanOpticsMath
