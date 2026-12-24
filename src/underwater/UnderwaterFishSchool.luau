--!nonstrict
--[[
UnderwaterFishSchool - compact deterministic fish-school simulation (client).

One school = ONE simulated centre point (fixed step accumulator, 6-12 Hz) plus
N deterministic fish offsets evaluated analytically from the interpolated
centre. There is no per-fish physics, no server replication and no per-fish
state table beyond static offsets/phases.

Methods:
  School.new(spec) -> school
  school:update(dt, diverPosition?, neighborCenters?) -> fixed-step sim (accumulator)
  school:getCenter() -> Vector3 interpolated
  school:getHeading() -> Vector3 unit
  school:getFishTransform(index, time) -> CFrame
  school:getFishOffset(index, time) -> Vector3 local offset (for visuals)
  school:buildVisual(parent, manifest, pool) -> { parts = {BasePart}, ... }
  school:destroyVisual()

`spec` fields (all optional except species/home):
  id, zoneId, species ("Herring"|"Cod"|"Ling"|"Mackerel"|"Angler"),
  seed (number), home (Vector3), halfExtents (Vector3), count (number),
  minDepth/maxDepth (studs below surface), surfaceY (number, default 0),
  stepHz (default 8, clamped 6..12), fleeRadius, weights = {cohesion,
  separation, alignment, flee}

Deterministic: all randomness comes from the integer seed (hash streams), so
the same server seed + zone + species produce identical schools on every
client.  Depth bands are relative to `surfaceY` (zone water line).

Visuals use assets/models/underwater/asset_manifest.json entries (keyed by
species) when an uploaded `assetId` is present (MeshPart).  Otherwise the
documented procedural fallback is used: a single anchored low-poly Part per
fish (SpecialMesh Wedge silhouette, species colour, cast shadows off,
CanCollide/CanTouch/CanQuery false).  Parts are reused via the director pool.
]]

local UnderwaterFishSchool = {}
UnderwaterFishSchool.__index = UnderwaterFishSchool

-- Species table (visual + motion defaults). Distances in studs, seconds.
UnderwaterFishSchool.Species = {
	Herring = {
		modelKey = "Fish_Herring_A",
		count = 22,
		length = 1.6,
		color = Color3.fromRGB(168, 190, 202),
		breachColor = Color3.fromRGB(214, 228, 234),
		radius = 7.0,
		speed = 4.6,
		maxSpeed = 8.5,
		verticalSpeed = 1.1,
		minDepth = 12,
		maxDepth = 34,
		wander = 0.55,
		swayHz = 2.4,
	},
	Cod = {
		modelKey = "Fish_Cod_A",
		count = 10,
		length = 2.6,
		color = Color3.fromRGB(122, 122, 98),
		breachColor = Color3.fromRGB(176, 168, 132),
		radius = 8.0,
		speed = 3.4,
		maxSpeed = 6.4,
		verticalSpeed = 1.0,
		minDepth = 28,
		maxDepth = 58,
		wander = 0.42,
		swayHz = 1.8,
	},
	Ling = {
		modelKey = "Fish_Ling_A",
		count = 7,
		length = 3.2,
		color = Color3.fromRGB(92, 100, 96),
		breachColor = Color3.fromRGB(142, 148, 132),
		radius = 9.0,
		speed = 2.9,
		maxSpeed = 5.6,
		verticalSpeed = 0.9,
		minDepth = 42,
		maxDepth = 82,
		wander = 0.36,
		swayHz = 1.5,
	},
	Mackerel = {
		modelKey = "Fish_Mackerel_A",
		count = 18,
		length = 1.8,
		color = Color3.fromRGB(78, 132, 148),
		breachColor = Color3.fromRGB(168, 208, 214),
		radius = 7.5,
		speed = 5.4,
		maxSpeed = 10.0,
		verticalSpeed = 1.2,
		minDepth = 6,
		maxDepth = 30,
		wander = 0.62,
		swayHz = 2.8,
	},
	Angler = {
		modelKey = "Fish_Angler_A",
		modelKeys = { "Fish_Anglerfish_A", "Fish_Angler_A" },
		count = 3,
		length = 2.2,
		color = Color3.fromRGB(56, 48, 58),
		breachColor = Color3.fromRGB(122, 96, 86),
		radius = 6.0,
		speed = 1.8,
		maxSpeed = 3.8,
		verticalSpeed = 0.7,
		minDepth = 62,
		maxDepth = 104,
		wander = 0.3,
		swayHz = 1.2,
	},
	-- Lantern Reef shallow sanctuary species (imported hero fish models).
	ReefFish = {
		modelKey = "Fish_ReefFish_A",
		count = 12,
		length = 1.7,
		color = Color3.fromRGB(190, 160, 120),
		breachColor = Color3.fromRGB(232, 208, 172),
		radius = 6.5,
		speed = 4.8,
		maxSpeed = 8.2,
		verticalSpeed = 1.0,
		minDepth = 3,
		maxDepth = 12,
		wander = 0.6,
		swayHz = 2.6,
	},
	Koi = {
		modelKey = "Fish_Koi_A",
		count = 4,
		length = 2.2,
		color = Color3.fromRGB(214, 120, 68),
		breachColor = Color3.fromRGB(246, 196, 120),
		radius = 6.0,
		speed = 3.2,
		maxSpeed = 6.0,
		verticalSpeed = 0.9,
		minDepth = 2,
		maxDepth = 10,
		wander = 0.45,
		swayHz = 2.0,
	},
	LongBass = {
		modelKey = "Fish_LongBass_A",
		count = 5,
		length = 2.3,
		color = Color3.fromRGB(112, 128, 104),
		breachColor = Color3.fromRGB(178, 190, 164),
		radius = 7.0,
		speed = 3.8,
		maxSpeed = 7.0,
		verticalSpeed = 1.0,
		minDepth = 4,
		maxDepth = 16,
		wander = 0.5,
		swayHz = 2.1,
	},
	LargemouthBass = {
		modelKey = "Fish_LargemouthBass_A",
		count = 4,
		length = 2.4,
		color = Color3.fromRGB(96, 114, 86),
		breachColor = Color3.fromRGB(160, 176, 138),
		radius = 6.5,
		speed = 3.6,
		maxSpeed = 6.6,
		verticalSpeed = 0.95,
		minDepth = 2,
		maxDepth = 12,
		wander = 0.48,
		swayHz = 1.9,
	},
}

local DEFAULT_WEIGHTS = {
	cohesion = 0.9,
	separation = 2.4,
	alignment = 1.2,
	flee = 14.0,
}

local MIN_STEP_HZ = 6
local MAX_STEP_HZ = 12
local DEFAULT_STEP_HZ = 8

-- Deterministic 32-bit hash streams -----------------------------------------
local function hashU32(a, b, c)
	local h = (a or 0) % 4294967296
	h = (h * 2654435761 + (b or 0) * 40503 + (c or 0) * 668265263 + 0x9E3779B9) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 15))
	h = (h * 2246822519) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 13))
	h = (h * 3266489917) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 16))
	return h
end

local function hashUnit(a, b, c)
	return hashU32(a, b, c) / 4294967296
end

-- Signed unit in [-1, 1)
local function hashSigned(a, b, c)
	return hashUnit(a, b, c) * 2 - 1
end

UnderwaterFishSchool.hashU32 = hashU32
UnderwaterFishSchool.hashUnit = hashUnit

local function clampSafe(v, lo, hi, fallback)
	if type(v) ~= "number" or v ~= v then
		return fallback
	end
	return math.clamp(v, lo, hi)
end

local SPECIES_ALIASES = {
	Anglerfish = "Angler",
	Angler = "Angler",
	Herring = "Herring",
	Cod = "Cod",
	Ling = "Ling",
	Mackerel = "Mackerel",
}

function UnderwaterFishSchool.resolveSpecies(name)
	if type(name) ~= "string" then
		return nil
	end
	local resolved = SPECIES_ALIASES[name] or SPECIES_ALIASES[string.lower(name)]
	if resolved ~= nil and UnderwaterFishSchool.Species[resolved] ~= nil then
		return resolved
	end
	-- Case-insensitive fallback.
	local lower = string.lower(name)
	for key in pairs(UnderwaterFishSchool.Species) do
		if string.lower(key) == lower then
			return key
		end
	end
	return nil
end

local function saltSeed(seed, species, stream)
	local s = (seed or 0) % 4294967296
	local sp = 0
	for i = 1, #species do
		sp = (sp * 31 + string.byte(species, i)) % 4294967296
	end
	return hashU32(s, sp, stream or 0)
end

-- Pack a spec from server-side zone/species data deterministically.
function UnderwaterFishSchool.makeSpec(zone, species, index, seed)
	local sp = UnderwaterFishSchool.Species[species] or UnderwaterFishSchool.Species.Herring
	local zoneSeed = (zone.seed or seed or 0) + (index or 0) * 7919
	local h = saltSeed(zoneSeed, species, index or 0)
	local angle = hashUnit(h, 1, 0) * math.pi * 2
	local radius = (zone.radius or 40) * (0.15 + hashUnit(h, 2, 0) * 0.6)
	local zx = zone.center and zone.center.X or 0
	local zz = zone.center and zone.center.Z or 0
	local floorY = zone.floorY or -60
	local minDepth = zone.minDepth or sp.minDepth
	local maxDepth = zone.maxDepth or sp.maxDepth
	local surfaceY = zone.surfaceY or 0
	local depth = minDepth + (maxDepth - minDepth) * hashUnit(h, 3, 0)
	local home = Vector3.new(zx + math.cos(angle) * radius, math.max(floorY + 2, surfaceY - depth), zz + math.sin(angle) * radius)
	local half = zone.halfExtents or Vector3.new(zone.radius or 40, math.max(4, (maxDepth - minDepth) * 0.5 + 4), zone.radius or 40)
	return {
		id = string.format("%s_%s_%d", tostring(zone.id or zone.name or "zone"), species, index or 1),
		zoneId = zone.id or zone.name,
		species = species,
		seed = h,
		home = home,
		halfExtents = half,
		count = zone.schoolSize or sp.count,
		minDepth = minDepth,
		maxDepth = maxDepth,
		floorY = floorY,
		surfaceY = surfaceY,
		stepHz = zone.stepHz or DEFAULT_STEP_HZ,
		fleeRadius = zone.fleeRadius or 14,
		weights = zone.weights,
	}
end

function UnderwaterFishSchool.new(spec)
	spec = spec or {}
	local speciesName = UnderwaterFishSchool.resolveSpecies(spec.species) or "Herring"
	local sp = UnderwaterFishSchool.Species[speciesName] or UnderwaterFishSchool.Species.Herring
	local seed = math.floor(spec.seed or 0)
	local home = spec.home or Vector3.new(0, -20, 0)
	local half = spec.halfExtents or Vector3.new(sp.radius * 2, 4, sp.radius * 2)

	local self = setmetatable({}, UnderwaterFishSchool)
	self.Id = spec.id or speciesName
	self.ZoneId = spec.zoneId or "zone"
	self.SpeciesName = speciesName
	self.Species = sp
	self.Seed = seed
	self.Home = home
	self.Pos = home
	self.PrevPos = home
	self.Vel = Vector3.zero
	self.Heading = Vector3.new(1, 0, 0)
	self.HalfExtents = half
	self.Count = math.clamp(math.floor(spec.count or sp.count), 1, 64)
	self.MinDepth = spec.minDepth or sp.minDepth
	self.MaxDepth = spec.maxDepth or sp.maxDepth
	self.FloorY = spec.floorY or -150
	self.SurfaceY = spec.surfaceY or 0
	self.StepHz = math.clamp(spec.stepHz or DEFAULT_STEP_HZ, MIN_STEP_HZ, MAX_STEP_HZ)
	self.StepDt = 1 / self.StepHz
	self.Accumulator = 0
	self.Alpha = 0
	self.SimTime = 0
	self.FleeTimer = 0
	self.WanderPhase = hashUnit(seed, 11, 0) * math.pi * 2
	self.Weights = {
		cohesion = clampSafe(spec.weights and spec.weights.cohesion, 0, 10, DEFAULT_WEIGHTS.cohesion),
		separation = clampSafe(spec.weights and spec.weights.separation, 0, 10, DEFAULT_WEIGHTS.separation),
		alignment = clampSafe(spec.weights and spec.weights.alignment, 0, 10, DEFAULT_WEIGHTS.alignment),
		flee = clampSafe(spec.weights and spec.weights.flee, 0, 60, DEFAULT_WEIGHTS.flee),
	}
	self.FleeRadius = clampSafe(spec.fleeRadius, 4, 40, 14)
	self.SimTicks = 0
	self.DiverDistance = math.huge
	self.Fleeing = false

	-- Static per-fish offsets/phases (deterministic, never evolved by physics).
	self.offAt = table.create(self.Count)
	self.offPhase = table.create(self.Count)
	self.offAmp = table.create(self.Count)
	self.offTilt = table.create(self.Count)
	for i = 1, self.Count do
		local a = hashUnit(seed, i, 1) * math.pi * 2
		local r = math.sqrt(hashUnit(seed, i, 2)) * sp.radius
		local y = hashSigned(seed, i, 3) * math.min(2.2, half.Y * 0.55)
		self.offAt[i] = Vector3.new(math.cos(a) * r, y, math.sin(a) * r * 1.35)
		self.offPhase[i] = hashUnit(seed, i, 4) * math.pi * 2
		self.offAmp[i] = 0.55 + hashUnit(seed, i, 5) * 0.85
		self.offTilt[i] = hashSigned(seed, i, 6) * 0.35
	end

	self.Visual = nil
	self.Visible = false
	return self
end

function UnderwaterFishSchool:_wrapCenter(p)
	local hx, hy, hz = self.HalfExtents.X, self.HalfExtents.Y, self.HalfExtents.Z
	local home = self.Home
	local dx = p.X - home.X
	local dz = p.Z - home.Z
	local wrapped = false
	if dx > hx then
		p = Vector3.new(p.X - hx * 2, p.Y, p.Z)
		wrapped = true
	elseif dx < -hx then
		p = Vector3.new(p.X + hx * 2, p.Y, p.Z)
		wrapped = true
	end
	if dz > hz then
		p = Vector3.new(p.X, p.Y, p.Z - hz * 2)
		wrapped = true
	elseif dz < -hz then
		p = Vector3.new(p.X, p.Y, p.Z + hz * 2)
		wrapped = true
	end
	local minY = math.max(self.FloorY + 1.5, self.SurfaceY - self.MaxDepth)
	local maxY = self.SurfaceY - self.MinDepth
	if minY > maxY then
		local mid = (minY + maxY) * 0.5
		minY, maxY = mid - 1, mid + 1
	end
	if p.Y < minY then
		p = Vector3.new(p.X, minY, p.Z)
		wrapped = true
	elseif p.Y > maxY then
		p = Vector3.new(p.X, maxY, p.Z)
		wrapped = true
	end
	return p, wrapped
end

function UnderwaterFishSchool:_stepOnce(dt, diverPos, neighbors)
	local sp = self.Species
	local w = self.Weights
	local pos = self.Pos
	local vel = self.Vel

	self.SimTime += dt
	self.WanderPhase += dt * (0.6 + self.Seed % 7 * 0.05)

	-- Desired velocity: cohesion toward home/anchor, aligned with current
	-- heading, plus deterministic wander, bounded to the species speed.
	local toHome = self.Home - pos
	local homeDist = toHome.Magnitude
	local desired = self.Heading * sp.speed
	if homeDist > 0.01 then
		local pull = math.min(1, homeDist / math.max(4, sp.radius)) * w.cohesion
		desired += (toHome / homeDist) * (sp.speed * pull)
	end
	local wander = Vector3.new(
		math.sin(self.WanderPhase * 0.7 + 1.3),
		math.sin(self.WanderPhase * 0.9) * 0.35,
		math.cos(self.WanderPhase * 0.63)
	)
	desired += wander * (sp.wander * sp.speed * 0.35)
	if homeDist < 2 then
		-- Slow down at anchor so the school mills rather than overshoots.
		desired *= 0.55
	end

	-- Alignment with neighbours (other nearby schools): mild same-heading steer.
	if neighbors ~= nil then
		local sep = Vector3.zero
		local n = math.min(#neighbors, 4)
		for i = 1, n do
			local otherPos = neighbors[i].Pos or neighbors[i]
			local d = pos - otherPos
			local m = d.Magnitude
			if m > 0.01 and m < 26 then
				sep += d / m * (1 - m / 26)
			end
		end
		desired += sep * (w.separation * sp.speed * 0.35)
	end

	-- Flee from a nearby diver, then regroup to home when clear.
	self.Fleeing = false
	if diverPos ~= nil then
		local away = pos - diverPos
		local dist = away.Magnitude
		self.DiverDistance = dist
		if dist < self.FleeRadius then
			self.Fleeing = true
			self.FleeTimer = 1.6
			local dir = if dist > 0.05 then away / dist else Vector3.new(hashSigned(self.Seed, 1, 9), 0.2, hashSigned(self.Seed, 2, 9))
			local strength = (1 - dist / self.FleeRadius)
			desired += dir * (w.flee * sp.speed * strength)
			-- vertical scatter away from the diver's depth
			desired += Vector3.new(0, if pos.Y >= diverPos.Y then 1 else -1, 0) * (sp.verticalSpeed * 2.2 * strength)
		end
	end
	if not self.Fleeing and self.FleeTimer > 0 then
		self.FleeTimer = math.max(0, self.FleeTimer - dt)
		-- Regroup: urgent pull back toward the home anchor.
		if homeDist > 0.5 then
			desired += (toHome / homeDist) * (sp.speed * 1.4 * w.cohesion)
		end
	end

	-- Soft boundary steering (keeps fish inside the zone before the hard wrap).
	local hx, hz = self.HalfExtents.X, self.HalfExtents.Z
	local dx = pos.X - self.Home.X
	local dz = pos.Z - self.Home.Z
	local margin = 0.75
	if dx > hx * margin then
		desired += Vector3.new(-(dx - hx * margin) / math.max(1, hx * 0.25), 0, 0) * sp.speed
	elseif dx < -hx * margin then
		desired += Vector3.new((-hx * margin - dx) / math.max(1, hx * 0.25), 0, 0) * sp.speed
	end
	if dz > hz * margin then
		desired += Vector3.new(0, 0, -(dz - hz * margin) / math.max(1, hz * 0.25)) * sp.speed
	elseif dz < -hz * margin then
		desired += Vector3.new(0, 0, (-hz * margin - dz) / math.max(1, hz * 0.25)) * sp.speed
	end

	local maxSpeed = if self.Fleeing then sp.maxSpeed else sp.speed * 1.25
	if desired.Magnitude > maxSpeed then
		desired = desired.Unit * maxSpeed
	end

	-- Critically-damped-ish steering (no springs per fish, single centre).
	local blend = math.clamp(2.2 * dt, 0, 1)
	vel += (desired - vel) * blend
	if vel.Magnitude > maxSpeed then
		vel = vel.Unit * maxSpeed
	end
	pos += vel * dt
	pos, _ = self:_wrapCenter(pos)
	self.Pos = pos
	if vel.Magnitude > 0.05 then
		local flat = Vector3.new(vel.X, 0, vel.Z)
		if flat.Magnitude > 0.05 then
			self.Heading = flat.Unit
		end
	end
	self.SimTicks += 1
end

-- Advance simulation with a fixed-step accumulator. Returns true if ticked.
function UnderwaterFishSchool:update(dt, diverPos, neighbors)
	if type(dt) ~= "number" or dt ~= dt or dt <= 0 then
		return false
	end
	local clampedDt = math.min(dt, 0.25)
	self.Accumulator += clampedDt
	local ticked = false
	local guard = 0
	while self.Accumulator >= self.StepDt and guard < 4 do
		self.PrevPos = self.Pos
		self:_stepOnce(self.StepDt, diverPos, neighbors)
		self.Accumulator -= self.StepDt
		guard += 1
		ticked = true
	end
	if guard >= 4 then
		-- Cap catch-up so a long hitch cannot spiral the centre.
		self.Accumulator = 0
	end
	self.Alpha = math.clamp(self.Accumulator / self.StepDt, 0, 1)
	return ticked
end

function UnderwaterFishSchool:getCenter()
	local a = self.Alpha
	return self.PrevPos:Lerp(self.Pos, a)
end

function UnderwaterFishSchool:getHeading()
	return self.Heading
end

-- Deterministic fish local offset (relative to the interpolated centre).
function UnderwaterFishSchool:getFishOffset(index, time)
	local i = ((index - 1) % self.Count) + 1
	local base = self.offAt[i]
	local phase = self.offPhase[i]
	local amp = self.offAmp[i]
	local t = time or self.SimTime
	local sway = math.sin(t * self.Species.swayHz + phase) * amp
	local drift = math.cos(t * 0.7 + phase) * 0.35 * amp
	return Vector3.new(base.X + drift, base.Y + sway * 0.35, base.Z + sway * 0.9)
end

-- Per-fish interpolated world CFrame; fish face their school heading with a
-- gentle tail wiggle. No per-fish physics.
function UnderwaterFishSchool:getFishTransform(index, time)
	local i = ((index - 1) % self.Count) + 1
	local center = self:getCenter()
	local off = self:getFishOffset(i, time)
	local heading = self.Heading
	local right = Vector3.new(-heading.Z, 0, heading.X)
	local pos = center + right * off.X + Vector3.new(0, off.Y, 0) + heading * off.Z
	local wig = math.sin((time or self.SimTime) * self.Species.swayHz + self.offPhase[i]) * self.offTilt[i] * 0.35
	local dir = (heading + Vector3.new(0, wig, 0))
	if dir.Magnitude < 0.01 then
		dir = Vector3.new(1, 0, 0)
	end
	-- Fish models export front -Z, up +Y: lookAt aligns -Z (LookVector) with
	-- the swim direction, so no extra yaw flip is needed.
	return CFrame.lookAt(pos, pos + dir)
end

-- Visual construction --------------------------------------------------------

local function normalizeManifestEntry(entry)
	if type(entry) ~= "table" then
		return nil
	end
	local id = entry.AssetIdString or entry.assetIdString or entry.assetId or entry.AssetId
	local assetId = nil
	if type(id) == "string" and id ~= "" then
		if string.match(id, "^rbxassetid://%d+$") then
			assetId = id
		else
			local digits = string.match(id, "(%d+)")
			if digits ~= nil then
				assetId = "rbxassetid://" .. digits
			end
		end
	elseif type(id) == "number" and id > 0 then
		assetId = "rbxassetid://" .. tostring(math.floor(id))
	end
	if assetId == nil then
		return nil
	end
	local dims = entry.dimensions or entry.Dimensions
	return { assetId = assetId, dimensions = dims }
end

local function findManifestEntry(manifest, sp)
	if manifest == nil or sp == nil then
		return nil
	end
	local assets = manifest.Assets or manifest.assets or manifest
	local keys = sp.modelKeys or { sp.modelKey }
	for i = 1, #keys do
		local key = keys[i]
		if key ~= nil then
			local entry = assets[key]
			local normalized = normalizeManifestEntry(entry)
			if normalized ~= nil then
				return normalized
			end
			-- Case-insensitive lookup.
			local lower = string.lower(key)
			for k, v in pairs(assets) do
				if type(k) == "string" and string.lower(k) == lower then
					normalized = normalizeManifestEntry(v)
					if normalized ~= nil then
						return normalized
					end
				end
			end
		end
	end
	return nil
end

local function makeProceduralFish(sp, length, color)
	local part = Instance.new("Part")
	part.Name = "Fish"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color or sp.color
	part.Size = Vector3.new(length * 0.34, length * 0.42, length * 0.9)
	part.CFrame = CFrame.new(0, -5000, 0)
	local mesh = Instance.new("SpecialMesh")
	mesh.Name = "FishMesh"
	mesh.MeshType = Enum.MeshType.Wedge
	mesh.Scale = Vector3.new(1, 1, 1)
	mesh.Parent = part
	return part
end

local function makeMeshFish(assetId, size, color)
	local part = Instance.new("MeshPart")
	part.Name = "Fish"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	part.Size = size
	part.CFrame = CFrame.new(0, -5000, 0)
	local ok = pcall(function()
		part.MeshId = assetId
	end)
	if not ok then
		-- Fall back to a procedural body if the MeshId is rejected.
		part:Destroy()
		return nil
	end
	return part
end

function UnderwaterFishSchool:buildVisual(parent, manifest, pool)
	if self.Visual ~= nil then
		return self.Visual
	end
	local sp = self.Species
	local entry = findManifestEntry(manifest, sp)
	local parts = table.create(self.Count)
	local assetId = if entry ~= nil and type(entry.assetId) == "string" and entry.assetId ~= "" then entry.assetId else nil
	local dims = entry ~= nil and entry.dimensions or nil
	local meshSize = Vector3.new(
		if dims ~= nil and dims.x then dims.x * 0.55 else sp.length * 0.55,
		if dims ~= nil and dims.y then dims.y * 1.5 else sp.length * 0.7,
		if dims ~= nil and dims.z then dims.z else sp.length
	)
	local usedMesh = 0
	for i = 1, self.Count do
		local part = nil
		if assetId ~= nil and pool ~= nil then
			local key = "Mesh:" .. assetId
			part = pool:acquireMesh(key, meshSize, sp.color)
			if part ~= nil then
				usedMesh += 1
			end
		end
		if part == nil and pool ~= nil then
			part = pool:acquireProcedural(sp.length, sp.color)
		end
		if part == nil then
			if assetId ~= nil then
				part = makeMeshFish(assetId, meshSize, sp.color)
			end
			if part == nil then
				part = makeProceduralFish(sp, sp.length, sp.color)
			end
		end
		part.Name = self.Id .. "_Fish" .. i
		part.Parent = parent
		parts[i] = part
	end
	self.Visual = {
		parts = parts,
		folder = nil,
		usedMesh = usedMesh,
		mode = if usedMesh > 0 then "MeshPart" else "ProceduralWedge",
	}
	return self.Visual
end

function UnderwaterFishSchool:updateVisual(time)
	local visual = self.Visual
	if visual == nil or not self.Visible then
		return
	end
	local parts = visual.parts
	local count = #parts
	for i = 1, count do
		local part = parts[i]
		if part ~= nil and part.Parent ~= nil then
			part.CFrame = self:getFishTransform(i, time)
		end
	end
end

function UnderwaterFishSchool:destroyVisual(pool)
	local visual = self.Visual
	if visual == nil then
		return
	end
	for i = 1, #visual.parts do
		local part = visual.parts[i]
		if part ~= nil then
			if pool ~= nil then
				pool:release(part)
			else
				part:Destroy()
			end
		end
	end
	self.Visual = nil
	self.Visible = false
end

return UnderwaterFishSchool
