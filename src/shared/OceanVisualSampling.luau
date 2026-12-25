--!strict
--[[
OceanVisualSampling - pure, allocation-light sampling weights shared by the
ocean mesh renderer, LOD rings and Lune tests. No Roblox services are touched.

Everything here answers one question: can the current mesh resolution actually
resolve a wave component, and how much should that component be faded or kept?
Short waves that fall below the vertex sampling budget are faded out of geometry
instead of aliasing into flickering triangles. The missing detail belongs in the
normal map, not in the geometry.

API:
  smooth01(value)                                -> 0..1 smoothed step
  smoothstep(edge0, edge1, value)                -> 0..1 smoothed step
  geometryWeight(wavelength, localGridSpacing, minSamples?, fullSamples?)
                                                 -> 0..1 weight (defaults 4/6)
  weightedAmplitude(baseAmplitude, wavelength, localGridSpacing, minSamples?, fullSamples?)
                                                 -> weighted amplitude
  ringSpacing(ring)                              -> vertex spacing for a ring
  ringWeight(wavelength, ring)                   -> 0..1 weight for a ring
  ringWaveWeight(component, ring)                -> component amplitude on a ring
  edgeFade(distance, startDistance?, fadeLength?) -> 0..1 fade-in across an edge
  fadeIn(edge0, edge1, value)                    -> smoothstep alias helper
  fadeOut(edge0, edge1, value)                   -> 1 - smoothstep
  planeBlend(position, planePoint, planeNormal, startDistance?, transitionLength?)
                                                 -> 0..1 transition across a gate plane

Sampling target: a, shortest geometric wavelength should have roughly 6..8
vertex intervals. Weight is 0 at minSamples (4), reaches 1 at fullSamples (6),
and is smooth in between.

Ring descriptors may use any of these common shapes:
  { Spacing = 7.5 } / { GridSpacing = 7.5 }
  { Size = 300, Cells = 40 }
  { Radius = 150, Segments = 64 }
  { Circumference = 900, Segments = 120 }
  { Radius = 150, AngularStep = math.rad(5.625) }
A bare number is accepted as the spacing directly.

All inputs are finite-guarded. Invalid wavelengths return 0 weight; invalid
rings return spacing 0 and weight 0; a non-positive grid spacing is treated as
infinitely fine (weight 1) because it cannot undersample anything.
]]

local OceanVisualSampling = {}

local TWO_PI = 2.0 * math.pi

local DEFAULT_MIN_SAMPLES = 4.0
local DEFAULT_FULL_SAMPLES = 6.0
local DEFAULT_TRANSITION_LENGTH = 20.0
local EPSILON = 1.0e-9

OceanVisualSampling.DEFAULT_MIN_SAMPLES = DEFAULT_MIN_SAMPLES
OceanVisualSampling.DEFAULT_FULL_SAMPLES = DEFAULT_FULL_SAMPLES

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

local function firstFinite(...: any): number?
	for index = 1, select("#", ...) do
		local value = select(index, ...)
		if isFiniteNumber(value) then
			return value
		end
	end
	return nil
end

-- Clamped smoothstep on [0, 1]. NaN maps to 0 so a bad sensor value can never
-- poison a mesh weight.
function OceanVisualSampling.smooth01(value: number): number
	if type(value) ~= "number" or value ~= value then
		return 0.0
	end
	if value <= 0.0 then
		return 0.0
	elseif value >= 1.0 then
		return 1.0
	end
	return value * value * (3.0 - 2.0 * value)
end

-- GLSL-style smoothstep, also safe for reversed or degenerate edges.
function OceanVisualSampling.smoothstep(edge0: number, edge1: number, value: number): number
	if not isFiniteNumber(edge0) or not isFiniteNumber(edge1) or type(value) ~= "number" or value ~= value then
		return 0.0
	end
	local span = edge1 - edge0
	if math.abs(span) <= EPSILON then
		return if value >= edge1 then 1.0 else 0.0
	end
	return OceanVisualSampling.smooth01((value - edge0) / span)
end

-- Weight in [0, 1] for whether a wave component of `wavelength` can be
-- represented by geometry whose vertices are `localGridSpacing` apart.
function OceanVisualSampling.geometryWeight(
	wavelength: number,
	localGridSpacing: number,
	minSamples: number?,
	fullSamples: number?
): number
	if type(wavelength) ~= "number" or wavelength ~= wavelength or wavelength <= 0.0 then
		return 0.0
	end
	if type(localGridSpacing) ~= "number" or localGridSpacing ~= localGridSpacing then
		return 0.0
	end
	if localGridSpacing == -math.huge then
		return 0.0
	end
	if localGridSpacing <= 0.0 then
		-- A zero/negative spacing cannot undersample anything.
		return 1.0
	end

	local minS = finiteNumber(minSamples, DEFAULT_MIN_SAMPLES)
	local fullS = finiteNumber(fullSamples, DEFAULT_FULL_SAMPLES)
	if minS < 0.0 then
		minS = 0.0
	end
	if fullS < minS then
		fullS = minS
	end

	local samples = wavelength / localGridSpacing
	if samples <= minS then
		return 0.0
	end
	if samples >= fullS then
		return 1.0
	end
	local span = fullS - minS
	if span <= EPSILON then
		return 1.0
	end
	return OceanVisualSampling.smooth01((samples - minS) / span)
end

-- Amplitude of a component after geometry anti-aliasing fade.
function OceanVisualSampling.weightedAmplitude(
	baseAmplitude: number,
	wavelength: number,
	localGridSpacing: number,
	minSamples: number?,
	fullSamples: number?
): number
	if not isFiniteNumber(baseAmplitude) then
		return 0.0
	end
	local amplitude = math.abs(baseAmplitude)
	if amplitude <= 0.0 then
		return 0.0
	end
	local weight = OceanVisualSampling.geometryWeight(wavelength, localGridSpacing, minSamples, fullSamples)
	local result = amplitude * weight
	if not isFiniteNumber(result) then
		return 0.0
	end
	return result
end

-- World-space vertex spacing for a ring descriptor. Returns 0 when the
-- descriptor does not carry enough finite information.
function OceanVisualSampling.ringSpacing(ring: any): number
	if isFiniteNumber(ring) then
		return if ring > 0.0 then ring else 0.0
	end
	if type(ring) ~= "table" then
		return 0.0
	end

	local direct = firstFinite(
		ring.Spacing,
		ring.spacing,
		ring.GridSpacing,
		ring.gridSpacing,
		ring.VertexSpacing,
		ring.vertexSpacing,
		ring.CellSize,
		ring.cellSize,
		ring.RadialSpacing,
		ring.radialSpacing
	)
	if direct ~= nil and direct > 0.0 then
		return direct
	end

	local cells = firstFinite(
		ring.Cells,
		ring.cells,
		ring.Segments,
		ring.segments,
		ring.SegmentCount,
		ring.segmentCount,
		ring.AngularSegments,
		ring.angularSegments,
		ring.Subdivisions,
		ring.subdivisions
	)
	local size = firstFinite(ring.Size, ring.size, ring.Width, ring.width, ring.Extent, ring.extent)
	if size ~= nil and cells ~= nil and size > 0.0 and cells > 0.0 then
		return size / cells
	end

	local radius = firstFinite(
		ring.Radius,
		ring.radius,
		ring.Distance,
		ring.distance,
		ring.DistanceFromCamera,
		ring.distanceFromCamera
	)
	if radius ~= nil and radius > 0.0 then
		local angularStep = firstFinite(ring.AngularStep, ring.angularStep, ring.AngleStep, ring.angleStep)
		if angularStep ~= nil and angularStep > 0.0 then
			return radius * angularStep
		end
		if cells ~= nil and cells > 0.0 then
			return (TWO_PI * radius) / cells
		end
	end

	local circumference = firstFinite(ring.Circumference, ring.circumference)
	if circumference ~= nil and circumference > 0.0 and cells ~= nil and cells > 0.0 then
		return circumference / cells
	end

	return 0.0
end

-- Geometry weight for one wavelength on a ring.
function OceanVisualSampling.ringWeight(wavelength: number, ring: any, minSamples: number?, fullSamples: number?): number
	local spacing = OceanVisualSampling.ringSpacing(ring)
	if spacing <= 0.0 then
		return 0.0
	end
	return OceanVisualSampling.geometryWeight(wavelength, spacing, minSamples, fullSamples)
end

local function firstComponentValue(component: any, ...: string): number?
	if type(component) ~= "table" then
		return nil
	end
	for index = 1, select("#", ...) do
		local value = component[select(index, ...)]
		if isFiniteNumber(value) then
			return value
		end
	end
	return nil
end

-- Weighted amplitude of a wave component on a ring. Component fields may use
-- either the OceanWaves naming (wavelength, amplitude) or the config naming
-- (Wavelength, BaseAmplitude). Missing amplitude defaults to 1 so the function
-- doubles as a pure weight query when only a wavelength is supplied.
function OceanVisualSampling.ringWaveWeight(component: any, ring: any, minSamples: number?, fullSamples: number?): number
	if type(component) ~= "table" then
		return 0.0
	end
	local wavelength = firstComponentValue(component, "wavelength", "Wavelength", "lambda", "Lambda")
	if wavelength == nil or wavelength <= 0.0 then
		return 0.0
	end
	local amplitude = firstComponentValue(
		component,
		"BaseAmplitude",
		"baseAmplitude",
		"amplitude",
		"Amplitude",
		"a"
	)
	if amplitude == nil then
		amplitude = 1.0
	end
	local spacing = OceanVisualSampling.ringSpacing(ring)
	if spacing <= 0.0 then
		return 0.0
	end
	return OceanVisualSampling.weightedAmplitude(amplitude, wavelength, spacing, minSamples, fullSamples)
end

-- Smooth fade from 0 at startDistance to 1 at startDistance + fadeLength.
-- Defaults match the cave-to-ocean transition band (20 studs).
function OceanVisualSampling.edgeFade(distance: number, startDistance: number?, fadeLength: number?): number
	if type(distance) ~= "number" or distance ~= distance then
		return 0.0
	end
	local start = finiteNumber(startDistance, 0.0)
	local length = finiteNumber(fadeLength, DEFAULT_TRANSITION_LENGTH)
	if length <= 0.0 then
		return if distance >= start then 1.0 else 0.0
	end
	return OceanVisualSampling.smoothstep(start, start + length, distance)
end

function OceanVisualSampling.fadeIn(edge0: number, edge1: number, value: number): number
	return OceanVisualSampling.smoothstep(edge0, edge1, value)
end

function OceanVisualSampling.fadeOut(edge0: number, edge1: number, value: number): number
	return 1.0 - OceanVisualSampling.smoothstep(edge0, edge1, value)
end

local function isFiniteVector3(value: any): boolean
	return typeof(value) == "Vector3"
		and isFiniteNumber(value.X)
		and isFiniteNumber(value.Y)
		and isFiniteNumber(value.Z)
end

-- Shared transition alpha across an oriented gate plane. The normal need not be
-- unit length; a degenerate plane returns 0 (still cave / not yet ocean).
function OceanVisualSampling.planeBlend(
	position: any,
	planePoint: any,
	planeNormal: any,
	startDistance: number?,
	transitionLength: number?
): number
	if not isFiniteVector3(position) or not isFiniteVector3(planePoint) or not isFiniteVector3(planeNormal) then
		return 0.0
	end
	local magnitude = planeNormal.Magnitude
	if magnitude <= EPSILON then
		return 0.0
	end
	local normal = planeNormal / magnitude
	local signedDistance = (position - planePoint):Dot(normal)
	return OceanVisualSampling.edgeFade(signedDistance, startDistance, transitionLength)
end

-- Expose clamp/finite helpers for sibling pure modules without duplicating
-- their guards in tests.
OceanVisualSampling.isFiniteNumber = isFiniteNumber
OceanVisualSampling.clamp01 = function(value: any): number
	if not isFiniteNumber(value) then
		return 0.0
	end
	return clamp(value, 0.0, 1.0)
end

return OceanVisualSampling
