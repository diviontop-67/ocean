--!nonstrict
--[[
ShipAssemblySetup - builds the TEMPEST TIDE ship rig (placeholder medium
4-person sailing ship, or auto-fit from Workspace.ShipVisualModel).

Everything the physics controllers need is created here:
  Workspace.ExistingShip (Model, Persistent, PrimaryPart = ShipRoot)
    ShipRoot            invisible unanchored mass-carrying Part
    Visual              welded Massless decorative parts (or imported model)
    CollisionProxy      invisible welded hull proxies (group ShipCollision)
    BuoyancyPoints      Folder of 10 Attachments (AreaWeight sums to 1)
    BowRef / SternRef / ... force + clearance Attachments
    Seats               HelmSeat, PortSeat, StarboardSeat, LookoutSeat

Ship local axes: forward = -Z, starboard = +X, up = +Y.
]]

local ShipAssemblySetup = {}

local GROUPS = {
	ShipVisual = "ShipVisual",
	ShipCollision = "ShipCollision",
	ShipDeck = "ShipDeck",
	ShipRail = "ShipRail",
	Crew = "Crew",
	CrewSeated = "CrewSeated",
	TunnelCollision = "TunnelCollision",
	WaterfallVFX = "WaterfallVFX",
	Decorative = "Decorative",
}
ShipAssemblySetup.CollisionGroups = GROUPS

local ALL_GROUPS = {
	"ShipVisual",
	"ShipCollision",
	"ShipDeck",
	"ShipRail",
	"Crew",
	"CrewSeated",
	"TunnelCollision",
	"WaterfallVFX",
	"Decorative",
}

local PROBE_ORDER = {
	"BowPort",
	"BowStarboard",
	"ForwardPort",
	"ForwardStarboard",
	"MidPort",
	"MidStarboard",
	"AftPort",
	"AftStarboard",
	"SternPort",
	"SternStarboard",
}

local PROBE_SPEC = {
	BowPort = { x = -1, z = -0.375, area = 0.06, drag = 1.3, bow = true, port = true },
	BowStarboard = { x = 1, z = -0.375, area = 0.06, drag = 1.3, bow = true, port = false },
	ForwardPort = { x = -1, z = -0.1964, area = 0.11, drag = 1.6, bow = false, port = true },
	ForwardStarboard = { x = 1, z = -0.1964, area = 0.11, drag = 1.6, bow = false, port = false },
	MidPort = { x = -1, z = 0, area = 0.15, drag = 2.0, bow = false, port = true },
	MidStarboard = { x = 1, z = 0, area = 0.15, drag = 2.0, bow = false, port = false },
	AftPort = { x = -1, z = 0.1964, area = 0.12, drag = 1.8, bow = false, port = true },
	AftStarboard = { x = 1, z = 0.1964, area = 0.12, drag = 1.8, bow = false, port = false },
	SternPort = { x = -1, z = 0.3571, area = 0.06, drag = 1.4, bow = false, port = true },
	SternStarboard = { x = 1, z = 0.3571, area = 0.06, drag = 1.4, bow = false, port = false },
}
ShipAssemblySetup.PROBE_ORDER = PROBE_ORDER
ShipAssemblySetup.PROBE_SPEC = PROBE_SPEC

-- Waterline / ballast constants (mirror ShipConfig.Ship + ShipConfig.Buoyancy).
-- Pure helpers below are exported so Lune tests can validate the layout without
-- constructing Instances.
local DEFAULT_PROBE_PLANE_Y = -4.0
local DEFAULT_TARGET_PROBE_DEPTH = 2.25
local DEFAULT_WATERLINE_LOCAL_Y = -1.75
local DEFAULT_MAX_SUBMERGENCE_MULTIPLIER = 1.7
local HULL_WATERLINE_RATIO = 0.04375 -- 40 stud height -> -1.75 underslung waterline

ShipAssemblySetup.DEFAULTS = {
	ProbePlaneY = DEFAULT_PROBE_PLANE_Y,
	TargetProbeDepth = DEFAULT_TARGET_PROBE_DEPTH,
	WaterlineLocalY = DEFAULT_WATERLINE_LOCAL_Y,
	MaxSubmergenceMultiplier = DEFAULT_MAX_SUBMERGENCE_MULTIPLIER,
}

-- Default placeholder hull dimensions (56x18 brigantine, DeckY 3.0).
-- ShipLayout.DEFAULT_DIMS mirrors these values.
ShipAssemblySetup.DEFAULT_DIMS = table.freeze({
	Length = 56,
	Beam = 18,
	Height = 40,
	TargetDraft = 3.5,
	ProbePlaneY = DEFAULT_PROBE_PLANE_Y,
	TargetProbeDepth = DEFAULT_TARGET_PROBE_DEPTH,
	WaterlineLocalY = DEFAULT_WATERLINE_LOCAL_Y,
	DeckY = 3.0,
	HullBottomY = -6.1, -- placeholder keel bottom (Keel center -4.8, height 2.6)
})

ShipAssemblySetup.BALLAST_SPEC = {
	Name = "PhysicalKeelBallast",
	Density = 2.0,
	-- LocalY is derived by resolveBallastLocalY from resolved hull bottom /
	-- probe plane / waterline (never a fixed Y above a deeper imported keel).
	SizeY = 1.5,
	SizeXBeam = 0.22,
	SizeZLength = 0.48,
	Massless = false,
}

local function finiteNumber(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

--- Resolve probe plane local Y from an explicit marker Y or dims.ProbePlaneY.
-- Never derived from TargetProbeDepth.
function ShipAssemblySetup.resolveProbePlaneY(dims, markerY)
	if finiteNumber(markerY) then
		return markerY
	end
	if dims ~= nil and finiteNumber(dims.ProbePlaneY) then
		return dims.ProbePlaneY
	end
	return DEFAULT_PROBE_PLANE_Y
end

--- Measured hull waterline local Y fallback when no ShipWaterline marker exists.
function ShipAssemblySetup.measureHullWaterlineLocalY(height)
	local h = if finiteNumber(height) and height > 0 then height else 40
	return -math.clamp(h * HULL_WATERLINE_RATIO, 0.5, 6.0)
end

--- Resolve the waterline local Y: explicit attachment > dims.WaterlineLocalY > measured hull.
function ShipAssemblySetup.resolveWaterlineLocalY(probeY, dims, attachmentY, height)
	local wy = nil
	if finiteNumber(attachmentY) then
		wy = attachmentY
	elseif dims ~= nil and finiteNumber(dims.WaterlineLocalY) then
		wy = dims.WaterlineLocalY
	else
		wy = ShipAssemblySetup.measureHullWaterlineLocalY(height or (dims and dims.Height))
	end
	if finiteNumber(probeY) and wy <= probeY + 0.01 then
		local fallback = if dims ~= nil and finiteNumber(dims.TargetProbeDepth) and dims.TargetProbeDepth > 0
			then dims.TargetProbeDepth else DEFAULT_TARGET_PROBE_DEPTH
		wy = probeY + fallback
	end
	return wy
end

--- Target probe depth = waterline local Y - probe plane local Y.
function ShipAssemblySetup.resolveTargetProbeDepth(probeY, waterlineLocalY)
	local depth = (waterlineLocalY or DEFAULT_WATERLINE_LOCAL_Y) - (probeY or DEFAULT_PROBE_PLANE_Y)
	if not finiteNumber(depth) or depth <= 0 then
		return DEFAULT_TARGET_PROBE_DEPTH
	end
	return depth
end

--- Max probe submergence cap from target probe depth.
function ShipAssemblySetup.resolveMaxSubmergence(targetProbeDepth)
	local depth = if finiteNumber(targetProbeDepth) and targetProbeDepth > 0 then targetProbeDepth else DEFAULT_TARGET_PROBE_DEPTH
	return depth * DEFAULT_MAX_SUBMERGENCE_MULTIPLIER
end

--- Resolve the ballast center local Y so the keel mass sits flush with the hull
-- bottom (or deeper), always below the resolved probe plane and waterline.
-- Imported ships supply dims.HullBottomY; otherwise the bottom is inferred from
-- Height (imported root sits 25% of bbox height above the bottom) or one draft
-- below the probe plane.
function ShipAssemblySetup.resolveBallastLocalY(dims, sizeY)
	local spec = ShipAssemblySetup.BALLAST_SPEC
	local d = dims or {}
	local height = math.max(if finiteNumber(sizeY) then sizeY else spec.SizeY, 0.01)
	local halfY = height * 0.5
	local probeY = ShipAssemblySetup.resolveProbePlaneY(d)
	local waterlineY = ShipAssemblySetup.resolveWaterlineLocalY(probeY, d, nil, d.Height)
	local bottomY
	if finiteNumber(d.HullBottomY) then
		bottomY = d.HullBottomY
	elseif finiteNumber(d.Height) and d.Height > 0 and finiteNumber(d.ProbePlaneY) then
		bottomY = -d.Height * 0.25 -- imported root is placed 25% of height above bbox bottom
	else
		local depth = math.max(waterlineY - probeY, 0.5)
		bottomY = probeY - depth -- default: one target draft below the probe plane
	end
	local y = bottomY + halfY
	-- Never let the ballast top rise above the waterline.
	local maxY = waterlineY - halfY - 0.1
	if y > maxY then
		y = maxY
	end
	return y
end

--- Pure ballast geometry/density descriptor for a dims table.
function ShipAssemblySetup.computeBallast(dims)
	local d = dims or {}
	local beam = if finiteNumber(d.Beam) and d.Beam > 0 then d.Beam else 18
	local length = if finiteNumber(d.Length) and d.Length > 0 then d.Length else 56
	local spec = ShipAssemblySetup.BALLAST_SPEC
	local size = Vector3.new(beam * spec.SizeXBeam, spec.SizeY, length * spec.SizeZLength)
	local volume = size.X * size.Y * size.Z
	return {
		name = spec.Name,
		size = size,
		localPosition = Vector3.new(0, ShipAssemblySetup.resolveBallastLocalY(d, size.Y), 0),
		density = spec.Density,
		massless = spec.Massless,
		volume = volume,
		mass = volume * spec.Density,
	}
end

local PALETTE = {
	Hull = Color3.fromRGB(92, 58, 35),
	HullDark = Color3.fromRGB(60, 36, 22),
	WoodMid = Color3.fromRGB(124, 84, 50),
	Deck = Color3.fromRGB(134, 100, 64),
	DeckDark = Color3.fromRGB(112, 82, 52),
	Trim = Color3.fromRGB(196, 208, 214),
	Gold = Color3.fromRGB(190, 150, 70),
	GoldDark = Color3.fromRGB(150, 112, 48),
	Mast = Color3.fromRGB(74, 52, 34),
	Rigging = Color3.fromRGB(36, 30, 26),
	Sail = Color3.fromRGB(224, 210, 180),
	SailShade = Color3.fromRGB(204, 188, 156),
	SailBand = Color3.fromRGB(120, 92, 54),
	Metal = Color3.fromRGB(44, 46, 52),
	Flag = Color3.fromRGB(22, 22, 24),
	Window = Color3.fromRGB(255, 196, 96),
	Lantern = Color3.fromRGB(255, 205, 138),
}

-- Cached handle lookup ---------------------------------------------------------
local handleCache = setmetatable({}, { __mode = "k" })
local lastHandle = nil

local function rememberHandle(handle)
	if handle ~= nil and handle.model ~= nil then
		handleCache[handle.model] = handle
		lastHandle = handle
	end
end

--- Return the cached handle for a ship model (or the active ExistingShip handle).
function ShipAssemblySetup.getHandle(model)
	if model ~= nil then
		local cached = handleCache[model]
		if cached ~= nil then
			return cached
		end
		if lastHandle ~= nil and lastHandle.model == model and lastHandle.model.Parent ~= nil then
			return lastHandle
		end
		handleCache[model] = nil
		return nil
	end
	local ws = nil
	pcall(function()
		ws = game:GetService("Workspace")
	end)
	local existing = if ws ~= nil then ws:FindFirstChild("ExistingShip") else nil
	if existing ~= nil then
		local cached = handleCache[existing]
		if cached ~= nil then
			return cached
		end
	end
	if lastHandle ~= nil and lastHandle.root ~= nil and lastHandle.root.Parent ~= nil then
		return lastHandle
	end
	return nil
end

-- Collision groups -------------------------------------------------------------
local collisionGroupsReady = false

--- Register the ship collision groups and their pairwise collidability.
function ShipAssemblySetup.ensureCollisionGroups()
	if collisionGroupsReady then
		return GROUPS
	end
	local okService, PhysicsService = pcall(function()
		return game:GetService("PhysicsService")
	end)
	if not okService or PhysicsService == nil then
		return GROUPS
	end
	for _, name in ipairs(ALL_GROUPS) do
		pcall(function()
			PhysicsService:RegisterCollisionGroup(name)
		end)
	end
	local function setPair(a, b, collidable)
		pcall(function()
			PhysicsService:CollisionGroupSetCollidable(a, b, collidable)
		end)
	end
	-- ShipVisual never collides with anything.
	for _, other in ipairs(ALL_GROUPS) do
		setPair("ShipVisual", other, false)
	end
	setPair("ShipVisual", "Default", false)
	-- WaterfallVFX + Decorative never block anything.
	for _, g in ipairs({ "WaterfallVFX", "Decorative" }) do
		for _, other in ipairs(ALL_GROUPS) do
			setPair(g, other, false)
		end
		setPair(g, "Default", false)
	end
	-- ShipCollision collides hulls, tunnel walls and solid world. Crew members are
	-- seated/welded onto the ship; if their colliders collided with the hull
	-- proxies every wave pitch crushed the character into the deck and exploded
	-- the rigid body, so Crew vs ShipCollision must be non-collidable.
	setPair("ShipCollision", "ShipCollision", true)
	setPair("ShipCollision", "TunnelCollision", true)
	setPair("ShipCollision", "Crew", false)
	setPair("ShipCollision", "Default", true)
	setPair("ShipCollision", "ShipVisual", false)
	setPair("ShipCollision", "WaterfallVFX", false)
	setPair("ShipCollision", "Decorative", false)
	-- Crew collides crew / tunnel / world (never its own ship hull).
	setPair("Crew", "Crew", true)
	setPair("Crew", "ShipCollision", false)
	setPair("Crew", "TunnelCollision", true)
	setPair("Crew", "Default", true)
	setPair("Crew", "ShipVisual", false)
	setPair("Crew", "WaterfallVFX", false)
	setPair("Crew", "Decorative", false)
	-- ShipDeck: invisible walkable deck slabs. Walking Crew stand on these; hull
	-- proxies and seated (CrewSeated) characters never touch them.
	setPair("ShipDeck", "ShipDeck", true)
	setPair("ShipDeck", "Crew", true)
	setPair("ShipDeck", "CrewSeated", false)
	setPair("ShipDeck", "ShipCollision", false)
	setPair("ShipDeck", "ShipRail", false)
	setPair("ShipDeck", "ShipVisual", false)
	setPair("ShipDeck", "WaterfallVFX", false)
	setPair("ShipDeck", "Decorative", false)
	setPair("ShipDeck", "TunnelCollision", true)
	setPair("ShipDeck", "Default", true)
	-- ShipRail: invisible bulwarks/rails that only block walking Crew so nobody is
	-- washed off the deck; no effect on hull physics, world or tunnel collision.
	for _, other in ipairs(ALL_GROUPS) do
		setPair("ShipRail", other, false)
	end
	setPair("ShipRail", "Crew", true)
	setPair("ShipRail", "Default", false)
	-- CrewSeated: sitting characters are welded to their Seat and must not
	-- collide with anything (prevents crush impulses on the rigid ship body).
	for _, other in ipairs(ALL_GROUPS) do
		setPair("CrewSeated", other, false)
	end
	setPair("CrewSeated", "Default", false)
	-- Tunnel collision group pairs.
	setPair("TunnelCollision", "TunnelCollision", true)
	setPair("TunnelCollision", "Default", true)
	setPair("TunnelCollision", "ShipVisual", false)
	setPair("TunnelCollision", "WaterfallVFX", false)
	setPair("TunnelCollision", "Decorative", false)
	setPair("Default", "Default", true)
	collisionGroupsReady = true
	return GROUPS
end

-- Instance helpers -------------------------------------------------------------
local function addWeld(root, part)
	local w = Instance.new("WeldConstraint")
	w.Name = "Weld_" .. part.Name
	w.Part0 = root
	w.Part1 = part
	w.Parent = root
	return w
end

local function makeAttachment(parent, name, position)
	local att = Instance.new("Attachment")
	att.Name = name
	att.Position = position
	att.Parent = parent
	return att
end

local function makeStrut(parent, root, baseCF, name, p1, p2, thickness, color, material)
	local mid = (p1 + p2) * 0.5
	local len = (p2 - p1).Magnitude
	local part = Instance.new("Part")
	part.Name = name
	part.Size = Vector3.new(thickness, thickness, len)
	part.CFrame = baseCF * CFrame.lookAt(mid, p2)
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Anchored = false
	part.Massless = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	addWeld(root, part)
	return part
end

-- Placeholder visual ship ------------------------------------------------------
-- Echoes the user's reference ship: warm weathered brown hull with dark
-- horizontal plank strakes and darker keel, gold/brass trim + ball finials on
-- the yards, 2 masts (taller main mast with 3 square cream sails, fore mast
-- with 3 cream sails), black pirate flag, raised stern castle with helm wheel
-- and golden arched stern windows, side cannon row, anchors, bowsprit with a
-- gold figurehead.  ~148 parts (budget <= 160).
local function buildPlaceholderVisual(root, baseCF, visual, dims)
	local L = dims.Length
	local B = dims.Beam
	local H = dims.Height
	local halfL = L * 0.5
	local halfB = B * 0.5
	local deckY = dims.DeckY

	local function vpart(name, size, offsetCF, color, material, shape)
		local part = Instance.new(if shape == "Wedge" then "WedgePart" else "Part")
		part.Name = name
		part.Size = size
		part.CFrame = baseCF * offsetCF
		part.Color = color
		part.Material = material or Enum.Material.SmoothPlastic
		part.Anchored = false
		part.Massless = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		if shape == "Cylinder" then
			part.Shape = Enum.PartType.Cylinder
		elseif shape == "Ball" then
			part.Shape = Enum.PartType.Ball
		end
		part.Parent = visual
		addWeld(root, part)
		return part
	end

	local function strut(name, p1, p2, thickness)
		return makeStrut(visual, root, baseCF, name, p1, p2, thickness or 0.18, PALETTE.Rigging, Enum.Material.SmoothPlastic)
	end

	-- Keel / posts / bottom ---------------------------------------------------
	vpart("Keel", Vector3.new(1.4, 2.6, halfL * 1.92), CFrame.new(0, -4.8, 0), PALETTE.HullDark)
	vpart("SternPost", Vector3.new(1.4, 8.0, 1.4), CFrame.new(0, -1.2, halfL - 0.8), PALETTE.HullDark)
	vpart("StemPost", Vector3.new(1.4, 7.0, 1.4), CFrame.new(0, -1.6, -halfL + 1.4), PALETTE.HullDark)
	vpart("HullBottomPort", Vector3.new(8.0, 0.8, halfL * 1.5), CFrame.new(-2.2, -4.9, 2), PALETTE.HullDark)
	vpart("HullBottomStarboard", Vector3.new(8.0, 0.8, halfL * 1.5), CFrame.new(2.2, -4.9, 2), PALETTE.HullDark)

	-- Hull strakes: 4 rows x 2 sides x (mid + bow wedge + stern) = 24 parts.
	local rowY = { -3.7, -2.2, -0.7, 0.8 }
	for r = 1, #rowY do
		local y = rowY[r]
		local color = if r % 2 == 0 then PALETTE.HullDark else PALETTE.Hull
		for side = -1, 1, 2 do
			local tag = if side < 0 then "Port" else "Starboard"
			vpart("StraightMid_" .. r .. tag, Vector3.new(1.0, 1.6, halfL * 1.28),
				CFrame.new(side * (halfB - 0.4), y, 4.5), color)
			vpart("StraightBow_" .. r .. tag, Vector3.new(1.0, 1.6, 12),
				CFrame.new(side * (halfB * 0.58), y, -19.5) * CFrame.Angles(0, math.rad(side * 30), 0), color, nil, "Wedge")
			vpart("StraightStern_" .. r .. tag, Vector3.new(1.0, 1.6, 8),
				CFrame.new(side * (halfB - 1.4), y, halfL - 4), color)
		end
	end
	-- Gold wale strip along the top strake.
	vpart("GoldWalePort", Vector3.new(0.35, 0.45, halfL * 1.56), CFrame.new(-(halfB + 0.05), 1.75, 2), PALETTE.Gold, Enum.Material.SmoothPlastic)
	vpart("GoldWaleStarboard", Vector3.new(0.35, 0.45, halfL * 1.56), CFrame.new(halfB + 0.05, 1.75, 2), PALETTE.Gold, Enum.Material.SmoothPlastic)

	-- Transom + gold trim --------------------------------------------------------
	vpart("Transom", Vector3.new(B * 0.78, 5.2, 1.0), CFrame.new(0, 0.4, halfL - 0.4), PALETTE.HullDark)
	vpart("TransomTrimTop", Vector3.new(B * 0.8, 0.4, 0.4), CFrame.new(0, 3.05, halfL - 0.1), PALETTE.Gold)
	vpart("TransomTrimLow", Vector3.new(B * 0.78, 0.4, 0.4), CFrame.new(0, -1.9, halfL - 0.1), PALETTE.GoldDark)

	-- Golden arched stern windows on the castle back face (2 parts each).
	for i = -1, 1 do
		local wx = i * 4.2
		vpart("SternWindowFrame_" .. (i + 2), Vector3.new(1.7, 1.9, 0.3), CFrame.new(wx, 4.15, halfL - 0.05), PALETTE.Gold)
		vpart("SternWindowGlass_" .. (i + 2), Vector3.new(1.05, 1.2, 0.36), CFrame.new(wx, 4.05, halfL), PALETTE.Window, Enum.Material.Neon)
	end

	-- Deck planks --------------------------------------------------------------
	for i = -4, 4 do
		local x = i * 1.8
		vpart("DeckPlank_" .. tostring(i + 5), Vector3.new(1.7, 0.4, halfL * 1.5),
			CFrame.new(x, deckY, 2), if i % 2 == 0 then PALETTE.Deck else PALETTE.DeckDark)
	end
	vpart("BowDeckPort", Vector3.new(4.5, 0.4, 8), CFrame.new(-2.6, deckY, -halfL * 0.86) * CFrame.Angles(0, math.rad(-20), 0), PALETTE.DeckDark)
	vpart("BowDeckStarboard", Vector3.new(4.5, 0.4, 8), CFrame.new(2.6, deckY, -halfL * 0.86) * CFrame.Angles(0, math.rad(20), 0), PALETTE.DeckDark)

	-- Gunwales: wood rail + gold cap -------------------------------------------
	vpart("GunwalePort", Vector3.new(0.8, 0.7, halfL * 1.64), CFrame.new(-(halfB - 0.1), deckY + 0.55, 2), PALETTE.HullDark)
	vpart("GunwaleStarboard", Vector3.new(0.8, 0.7, halfL * 1.64), CFrame.new(halfB - 0.1, deckY + 0.55, 2), PALETTE.HullDark)
	vpart("GunwaleCapPort", Vector3.new(0.5, 0.25, halfL * 1.6), CFrame.new(-(halfB - 0.1), deckY + 1.0, 2), PALETTE.Gold)
	vpart("GunwaleCapStarboard", Vector3.new(0.5, 0.25, halfL * 1.6), CFrame.new(halfB - 0.1, deckY + 1.0, 2), PALETTE.Gold)
	vpart("BowRailPort", Vector3.new(5.5, 0.6, 0.6), CFrame.new(-4.4, deckY + 0.65, -halfL * 0.86) * CFrame.Angles(0, math.rad(-35), 0), PALETTE.Gold)
	vpart("BowRailStarboard", Vector3.new(5.5, 0.6, 0.6), CFrame.new(4.4, deckY + 0.65, -halfL * 0.86) * CFrame.Angles(0, math.rad(35), 0), PALETTE.Gold)
	for i = 1, 4 do
		local z = -20 + (i - 1) * 10
		vpart("RailPostPort_" .. i, Vector3.new(0.3, 1.4, 0.3), CFrame.new(-(halfB - 0.1), deckY + 1.1, z), PALETTE.WoodMid)
		vpart("RailPostStarboard_" .. i, Vector3.new(0.3, 1.4, 0.3), CFrame.new(halfB - 0.1, deckY + 1.1, z), PALETTE.WoodMid)
	end

	-- Side cannon row: 5 short dark iron barrels per side ------------------------
	for i = -2, 2 do
		local z = i * 7.5 - 0.5
		vpart("CannonPort_" .. (i + 3), Vector3.new(1.1, 1.4, 1.4), CFrame.new(-(halfB + 0.25), 1.0, z), PALETTE.Metal, Enum.Material.Metal, "Cylinder")
		vpart("CannonStarboard_" .. (i + 3), Vector3.new(1.1, 1.4, 1.4), CFrame.new(halfB + 0.25, 1.0, z), PALETTE.Metal, Enum.Material.Metal, "Cylinder")
	end

	-- Anchors near the bow ------------------------------------------------------
	for side = -1, 1, 2 do
		local tag = if side < 0 then "Port" else "Starboard"
		vpart("AnchorShank" .. tag, Vector3.new(0.35, 2.4, 0.35), CFrame.new(side * 6.9, 0.4, -20.5), PALETTE.Metal, Enum.Material.Metal)
		vpart("AnchorArms" .. tag, Vector3.new(0.35, 0.35, 2.4), CFrame.new(side * 6.9, -0.7, -20.5), PALETTE.Metal, Enum.Material.Metal)
	end

	-- Bowsprit + gold dragon-ish figurehead --------------------------------------
	vpart("Bowsprit", Vector3.new(0.7, 0.7, 16), CFrame.new(0, 5.0, -halfL - 5) * CFrame.Angles(math.rad(-12), 0, 0), PALETTE.Mast)
	vpart("BowspritCollar", Vector3.new(1.0, 1.0, 1.2), CFrame.new(0, 4.2, -halfL - 1.5), PALETTE.Gold)
	vpart("FigureheadHead", Vector3.new(1.4, 2.0, 3.4), CFrame.new(0, 4.0, -halfL - 1.2) * CFrame.Angles(math.rad(10), 0, 0), PALETTE.Gold)
	vpart("FigureheadHornPort", Vector3.new(0.4, 1.6, 0.6), CFrame.new(-0.7, 5.6, -halfL - 1.6) * CFrame.Angles(math.rad(-25), 0, math.rad(18)), PALETTE.Gold)
	vpart("FigureheadHornStarboard", Vector3.new(0.4, 1.6, 0.6), CFrame.new(0.7, 5.6, -halfL - 1.6) * CFrame.Angles(math.rad(-25), 0, math.rad(-18)), PALETTE.Gold)

	-- Masts: shorter foremast (top y=30), taller mainmast (top y=38) -------------
	vpart("Foremast", Vector3.new(1.1, 28.0, 1.1), CFrame.new(0, 16.0, -10), PALETTE.Mast)
	vpart("Mainmast", Vector3.new(1.3, 36.0, 1.3), CFrame.new(0, 20.0, 6), PALETTE.Mast)
	vpart("ForeMastCollar", Vector3.new(1.6, 0.5, 1.6), CFrame.new(0, 4.6, -10), PALETTE.Gold)
	vpart("MainMastCollar", Vector3.new(1.8, 0.5, 1.8), CFrame.new(0, 4.6, 6), PALETTE.Gold)
	vpart("ForeTop", Vector3.new(3.0, 0.35, 3.0), CFrame.new(0, 24.5, -10), PALETTE.WoodMid)
	vpart("MainTop", Vector3.new(3.4, 0.35, 3.4), CFrame.new(0, 27.0, 6), PALETTE.WoodMid)
	vpart("MainMastFinial", Vector3.new(0.9, 0.9, 0.9), CFrame.new(0, 38.4, 6), PALETTE.Gold, Enum.Material.SmoothPlastic, "Ball")

	-- Yards with gold ball finials ------------------------------------------------
	local yards = {
		{ name = "MainYardLower", width = 16.0, y = 14.0, z = 6 },
		{ name = "MainYardMid", width = 14.0, y = 21.5, z = 6 },
		{ name = "MainYardTop", width = 11.0, y = 29.0, z = 6 },
		{ name = "ForeYardLower", width = 13.0, y = 9.5, z = -10 },
		{ name = "ForeYardMid", width = 11.0, y = 16.5, z = -10 },
		{ name = "ForeYardTop", width = 9.0, y = 23.5, z = -10 },
	}
	for _, yd in ipairs(yards) do
		vpart(yd.name, Vector3.new(yd.width, 0.5, 0.5), CFrame.new(0, yd.y, yd.z) * CFrame.Angles(0, 0, math.rad(3)), PALETTE.Mast)
		for side = -1, 1, 2 do
			local tag = if side < 0 then "Port" else "Starboard"
			vpart(yd.name .. "Finial" .. tag, Vector3.new(0.8, 0.8, 0.8),
				CFrame.new(side * (yd.width * 0.5 + 0.3), yd.y + 0.12, yd.z), PALETTE.Gold, Enum.Material.SmoothPlastic, "Ball")
		end
	end

	-- Square cream sails (3 on main, 3 on fore) + jib ----------------------------
	vpart("MainSailLower", Vector3.new(14.5, 7.5, 0.3), CFrame.new(0.8, 10.0, 6.3) * CFrame.Angles(0, 0, math.rad(3)), PALETTE.Sail)
	vpart("MainSailMid", Vector3.new(12.5, 6.5, 0.3), CFrame.new(0.8, 18.0, 6.3) * CFrame.Angles(0, 0, math.rad(3)), PALETTE.Sail)
	vpart("MainSailTop", Vector3.new(9.5, 5.6, 0.3), CFrame.new(0.8, 25.8, 6.3) * CFrame.Angles(0, 0, math.rad(3)), PALETTE.SailShade)
	vpart("ForeSailLower", Vector3.new(11.5, 6.4, 0.3), CFrame.new(0.8, 6.2, -9.7) * CFrame.Angles(0, 0, math.rad(3)), PALETTE.Sail)
	vpart("ForeSailMid", Vector3.new(9.8, 5.6, 0.3), CFrame.new(0.8, 13.2, -9.7) * CFrame.Angles(0, 0, math.rad(3)), PALETTE.Sail)
	vpart("ForeSailTop", Vector3.new(8.0, 5.4, 0.3), CFrame.new(0.8, 20.4, -9.7) * CFrame.Angles(0, 0, math.rad(3)), PALETTE.SailShade)
	vpart("JibSail", Vector3.new(6.5, 9.0, 0.3), CFrame.new(0, 8.5, -19.5) * CFrame.Angles(math.rad(-24), 0, math.rad(3)), PALETTE.Sail)
	vpart("MainSailBand", Vector3.new(14.6, 0.6, 0.36), CFrame.new(0.6, 7.6, 6.32) * CFrame.Angles(0, 0, math.rad(3)), PALETTE.SailBand)
	vpart("ForeSailBand", Vector3.new(11.6, 0.6, 0.36), CFrame.new(0.6, 4.4, -9.68) * CFrame.Angles(0, 0, math.rad(3)), PALETTE.SailBand)

	-- Black pirate flag at the main mast top -------------------------------------
	vpart("PirateFlag", Vector3.new(4.6, 2.6, 0.16), CFrame.new(2.5, 36.4, 6) * CFrame.Angles(0, math.rad(-8), math.rad(4)), PALETTE.Flag)
	vpart("PirateFlagSkull", Vector3.new(0.9, 0.9, 0.22), CFrame.new(2.3, 36.5, 5.95), PALETTE.Sail, Enum.Material.SmoothPlastic, "Ball")

	-- Rigging -----------------------------------------------------------------
	strut("RiggingForestay", Vector3.new(0, 30, -10), Vector3.new(0, 6.5, -halfL - 12), 0.18)
	strut("RiggingBackstay", Vector3.new(0, 38, 6), Vector3.new(0, 6.0, halfL - 0.5), 0.18)
	strut("RiggingMainToFore", Vector3.new(0, 27, 6), Vector3.new(0, 24.5, -10), 0.18)
	strut("RiggingShroudForePort", Vector3.new(0, 25, -10), Vector3.new(-(halfB - 0.1), deckY + 1.1, -6), 0.15)
	strut("RiggingShroudForeStarboard", Vector3.new(0, 25, -10), Vector3.new(halfB - 0.1, deckY + 1.1, -6), 0.15)
	strut("RiggingShroudMainPort", Vector3.new(0, 34, 6), Vector3.new(-(halfB - 0.1), deckY + 1.1, 10), 0.15)
	strut("RiggingShroudMainStarboard", Vector3.new(0, 34, 6), Vector3.new(halfB - 0.1, deckY + 1.1, 10), 0.15)

	-- Raised stern castle (quarterdeck) + rails ----------------------------------
	vpart("SternCastle", Vector3.new(halfB * 1.69, 2.2, 11.0), CFrame.new(0, 4.1, halfL - 5.5), PALETTE.HullDark)
	vpart("SternCastleDeck", Vector3.new(halfB * 1.62, 0.35, 10.4), CFrame.new(0, 5.27, halfL - 5.5), PALETTE.Deck)
	vpart("SternCastleRailBack", Vector3.new(halfB * 1.69, 0.7, 0.5), CFrame.new(0, 5.85, halfL - 0.5), PALETTE.Gold)
	vpart("SternCastleRailPort", Vector3.new(0.5, 0.7, 10.0), CFrame.new(-(halfB - 0.3), 5.85, halfL - 5.5), PALETTE.Gold)
	vpart("SternCastleRailStarboard", Vector3.new(0.5, 0.7, 10.0), CFrame.new(halfB - 0.3, 5.85, halfL - 5.5), PALETTE.Gold)
	vpart("CastleStep1", Vector3.new(2.4, 0.6, 1.2), CFrame.new(0, 3.35, halfL - 11.8), PALETTE.WoodMid)
	vpart("CastleStep2", Vector3.new(2.4, 1.1, 1.0), CFrame.new(0, 3.6, halfL - 12.8), PALETTE.WoodMid)

	-- Helm wheel on the stern castle ----------------------------------------------
	vpart("HelmPedestal", Vector3.new(0.7, 2.0, 0.7), CFrame.new(0, 6.2, 21.4), PALETTE.Mast)
	vpart("HelmHub", Vector3.new(0.5, 2.8, 2.8), CFrame.new(0, 7.25, 21.1) * CFrame.Angles(0, math.rad(90), 0), PALETTE.Mast, nil, "Cylinder")
	vpart("HelmSpokeV", Vector3.new(0.25, 3.4, 0.25), CFrame.new(0, 7.25, 21.1), PALETTE.Gold)
	vpart("HelmSpokeH", Vector3.new(3.4, 0.25, 0.25), CFrame.new(0, 7.25, 21.1), PALETTE.Gold)
	vpart("HelmSpokeD1", Vector3.new(0.25, 3.2, 0.25), CFrame.new(0, 7.25, 21.1) * CFrame.Angles(0, 0, math.rad(45)), PALETTE.Gold)
	vpart("HelmSpokeD2", Vector3.new(0.25, 3.2, 0.25), CFrame.new(0, 7.25, 21.1) * CFrame.Angles(0, 0, math.rad(-45)), PALETTE.Gold)

	-- Deckhouse + hatch between fore and main masts -------------------------------
	vpart("Deckhouse", Vector3.new(8.8, 2.6, 6.5), CFrame.new(0, 4.3, 14.0), PALETTE.HullDark)
	vpart("DeckhouseRoof", Vector3.new(9.8, 0.4, 7.5), CFrame.new(0, 5.85, 14.0), PALETTE.DeckDark)
	vpart("DeckhouseTrim", Vector3.new(10.0, 0.2, 7.7), CFrame.new(0, 6.1, 14.0), PALETTE.Gold)
	vpart("DeckHatch", Vector3.new(4.5, 0.7, 4.5), CFrame.new(0, 3.4, -4), PALETTE.DeckDark)

	-- Lanterns with PointLights on the stern castle -------------------------------
	local function lantern(name, pos, withLight)
		vpart(name .. "Post", Vector3.new(0.3, 2.2, 0.3), CFrame.new(pos.X, 6.0, pos.Z), PALETTE.Metal)
		local body = vpart(name, Vector3.new(0.9, 1.2, 0.9), CFrame.new(pos.X, 7.1, pos.Z), PALETTE.Lantern, Enum.Material.Neon)
		if withLight then
			local light = Instance.new("PointLight")
			light.Name = name .. "Light"
			light.Color = PALETTE.Lantern
			light.Brightness = 1.4
			light.Range = 18
			light.Shadows = false
			light.Parent = body
		end
		return body
	end
	lantern("SternLanternPort", Vector3.new(-(halfB * 0.7), 0, halfL - 1.4), true)
	lantern("SternLanternStarboard", Vector3.new(halfB * 0.7, 0, halfL - 1.4), true)
end

-- Collision proxy, probes, refs, seats -----------------------------------------
local function buildCollisionProxy(root, baseCF, collision, dims, isPlaceholder)
	local L = dims.Length
	local B = dims.Beam
	local deckY = dims.DeckY
	local halfL = L * 0.5
	local halfB = B * 0.5
	local group = GROUPS.ShipCollision

	local function proxy(name, className, size, offsetCF, groupName)
		local p = Instance.new(className)
		p.Name = name
		p.Size = size
		p.CFrame = baseCF * offsetCF
		p.Transparency = 1
		p.Anchored = false
		p.Massless = true
		p.CastShadow = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CanCollide = true
		p.CanTouch = true
		p.CanQuery = false
		pcall(function()
			p.CollisionGroup = groupName or group
		end)
		p.Color = Color3.fromRGB(255, 0, 200)
		p.Material = Enum.Material.SmoothPlastic
		p.Parent = collision
		addWeld(root, p)
		return p
	end

	local hullH = math.clamp(dims.Height * 0.125, 3.0, 8.0)
	local hullY = -hullH * 0.12
	proxy("HullMid", "Part", Vector3.new(B * 0.84, hullH, L * 0.6), CFrame.new(0, hullY, L * 0.03))
	proxy("BowWedge", "WedgePart", Vector3.new(B * 0.76, hullH, L * 0.215), CFrame.new(0, hullY, -halfL * 0.75))
	proxy("SternWedge", "WedgePart", Vector3.new(B * 0.76, hullH, L * 0.215),
		CFrame.new(0, hullY, halfL * 0.8) * CFrame.Angles(0, math.rad(180), 0))
	proxy("KeelBallast", "Part", Vector3.new(B * 0.5, 2.0, L * 0.62), CFrame.new(0, -(dims.TargetDraft * 1.2), 0))

	-- Walkable deck ------------------------------------------------------------
	-- Invisible walkable slabs (group ShipDeck) let walking Crew stand on the
	-- ship while seated Crew (CrewSeated) still ignores them completely.
	local deckWidth = B * 0.86
	local walkLength = L * 0.82
	local deckTop = deckY + 0.25
	proxy("DeckWalk", "Part", Vector3.new(deckWidth, 0.5, walkLength), CFrame.new(0, deckY, 1.0), GROUPS.ShipDeck)

	-- Low invisible rails on deck edges so walking crew cannot step off the ship.
	-- Group ShipRail only collides with walking Crew.
	local railHeight = 5.5
	local railThick = 0.6
	local railY = deckTop + railHeight * 0.5
	local mainZMin = 1.0 - walkLength * 0.5
	local mainZMax = 1.0 + walkLength * 0.5
	local sternFrontZ = if isPlaceholder then halfL - 10.7 else mainZMax
	local sideRailZMin = mainZMin + 0.4
	local sideRailZMax = math.min(sternFrontZ, mainZMax)
	local sideRailLen = math.max(sideRailZMax - sideRailZMin, 1)
	local sideRailZ = (sideRailZMin + sideRailZMax) * 0.5
	local sideRailX = deckWidth * 0.5 - 0.3
	proxy("DeckRailPort", "Part", Vector3.new(railThick, railHeight, sideRailLen),
		CFrame.new(-sideRailX, railY, sideRailZ), GROUPS.ShipRail)
	proxy("DeckRailStarboard", "Part", Vector3.new(railThick, railHeight, sideRailLen),
		CFrame.new(sideRailX, railY, sideRailZ), GROUPS.ShipRail)
	proxy("DeckRailBow", "Part", Vector3.new(deckWidth, railHeight, railThick),
		CFrame.new(0, railY, mainZMin + 0.3), GROUPS.ShipRail)

	if isPlaceholder then
		-- Raised stern castle deck (matches visual SternCastleDeck at y=5.27).
		local sternTop = 5.445
		proxy("SternCastleDeckWalk", "Part", Vector3.new(halfB * 1.62, 0.5, 10.4),
			CFrame.new(0, sternTop - 0.25, halfL - 5.5), GROUPS.ShipDeck)

		-- Walkable ramp from main deck up to the stern castle front edge.
		local rampRun = 1.8
		local rise = sternTop - deckTop
		local rampLen = math.sqrt(rampRun * rampRun + rise * rise)
		local rampAngle = math.atan2(rise, rampRun)
		local rampStartZ = (halfL - 10.7) - rampRun
		local rampEndZ = halfL - 10.7
		local rampMidZ = (rampStartZ + rampEndZ) * 0.5
		local rampMidY = (deckTop + sternTop) * 0.5
		local rampNormal = Vector3.new(0, rampRun / rampLen, -rise / rampLen)
		local rampThick = 0.6
		local rampCF = CFrame.new(Vector3.new(0, rampMidY, rampMidZ) - rampNormal * (rampThick * 0.5))
			* CFrame.Angles(-rampAngle, 0, 0)
		proxy("SternDeckRamp", "Part", Vector3.new(3.6, rampThick, rampLen + 0.3), rampCF, GROUPS.ShipDeck)

		-- Stern castle rails (sides + back + front sides leaving the ramp gap).
		local castleHalfW = halfB * 1.62 * 0.5 - 0.35
		local castleZ = halfL - 5.5
		local castleRailY = sternTop + railHeight * 0.5
		proxy("SternCastleRailPort", "Part", Vector3.new(railThick, railHeight, 10.4),
			CFrame.new(-castleHalfW, castleRailY, castleZ), GROUPS.ShipRail)
		proxy("SternCastleRailStarboard", "Part", Vector3.new(railThick, railHeight, 10.4),
			CFrame.new(castleHalfW, castleRailY, castleZ), GROUPS.ShipRail)
		proxy("SternCastleRailBack", "Part", Vector3.new(halfB * 1.62, railHeight, railThick),
			CFrame.new(0, castleRailY, halfL - 0.4), GROUPS.ShipRail)
		local frontRailW = castleHalfW - 1.9
		if frontRailW > 0.5 then
			local frontRailX = 1.9 + frontRailW * 0.5
			local frontRailZ = (halfL - 10.7) + 0.35
			proxy("SternCastleFrontRailPort", "Part", Vector3.new(frontRailW, railHeight, railThick),
				CFrame.new(-frontRailX, castleRailY, frontRailZ), GROUPS.ShipRail)
			proxy("SternCastleFrontRailStarboard", "Part", Vector3.new(frontRailW, railHeight, railThick),
				CFrame.new(frontRailX, castleRailY, frontRailZ), GROUPS.ShipRail)
		end
	end
end

-- Massful physical keel ballast (welded to ShipRoot, not in Visual/CollisionProxy).
-- Keeps the centre of mass low and adds real mass to AssemblyMass so the ship is
-- less tender and the buoyancy calibration sees the final measured mass.
local function buildPhysicalKeelBallast(shipModel, root, baseCF, dims)
	local info = ShipAssemblySetup.computeBallast(dims)
	local ballast = Instance.new("Part")
	ballast.Name = info.name
	ballast.Size = info.size
	ballast.CFrame = baseCF * CFrame.new(info.localPosition)
	ballast.Transparency = 1
	ballast.Anchored = false
	ballast.Massless = false
	ballast.CanCollide = false
	ballast.CanTouch = false
	ballast.CanQuery = false
	ballast.CastShadow = false
	ballast.TopSurface = Enum.SurfaceType.Smooth
	ballast.BottomSurface = Enum.SurfaceType.Smooth
	ballast.Color = Color3.fromRGB(30, 32, 36)
	ballast.Material = Enum.Material.Metal
	ballast.CollisionGroup = GROUPS.ShipVisual
	pcall(function()
		ballast.CustomPhysicalProperties = PhysicalProperties.new(info.density, 0.35, 0.15, 1, 1)
	end)
	ballast.Parent = shipModel
	addWeld(root, ballast)
	ballast:SetAttribute("BallastDensity", info.density)
	ballast:SetAttribute("BallastMassless", info.massless)
	return ballast
end

-- Deck-water (green water) sector probe attachments consumed by
-- ShipDeckWaterController.collectAttachmentOverrides. Positions use the
-- resolved ship-local dims so imported hulls get probes on their own deck.
local function buildDeckWaterAttachments(root, dims)
	local L = dims.Length or 56
	local B = dims.Beam or 18
	local H = dims.Height or 40
	local deckY = if finiteNumber(dims.DeckY) then dims.DeckY else 3.0
	local railHeight = math.clamp(H * 0.045, 1.2, 2.2)
	local railTop = deckY + railHeight
	local sectorArea = L * B * 0.72 * 0.25
	local sectorCapacity = math.clamp(sectorArea * 0.22, 30, 55)

	local function ensureAttachment(name, pos)
		local att = root:FindFirstChild(name)
		if att == nil or not att:IsA("Attachment") then
			att = makeAttachment(root, name, pos)
		else
			att.Position = pos
		end
		return att
	end

	local sectorPositions = {
		BowPort = Vector3.new(-B * 0.36, railTop, -L * 0.30),
		BowStarboard = Vector3.new(B * 0.36, railTop, -L * 0.30),
		AftPort = Vector3.new(-B * 0.36, railTop, L * 0.26),
		AftStarboard = Vector3.new(B * 0.36, railTop, L * 0.26),
	}
	for name, pos in pairs(sectorPositions) do
		local att = ensureAttachment("DeckWater_" .. name, pos)
		att:SetAttribute("RailTopY", railTop)
		att:SetAttribute("Area", sectorArea)
		att:SetAttribute("Capacity", sectorCapacity)
		att:SetAttribute("Sector", name)
	end

	local hatchY = deckY + 0.10
	local hatch = ensureAttachment("DeckWater_Hatch", Vector3.new(0, hatchY, L * 0.16))
	hatch:SetAttribute("RailTopY", railTop)
	hatch:SetAttribute("HatchY", hatchY)
	hatch:SetAttribute("DownfloodDepth", 0.10)
	hatch:SetAttribute("DepthThreshold", 0.10)
	hatch:SetAttribute("Threshold", 0.10)

	local scupperPort = ensureAttachment("DeckWater_ScupperPort", Vector3.new(-B * 0.44, deckY + 0.05, L * 0.10))
	scupperPort:SetAttribute("RailTopY", deckY + 0.05)
	scupperPort:SetAttribute("Side", "Port")
	scupperPort:SetAttribute("Kind", "Scupper")
	local scupperStarboard = ensureAttachment("DeckWater_ScupperStarboard", Vector3.new(B * 0.44, deckY + 0.05, L * 0.10))
	scupperStarboard:SetAttribute("RailTopY", deckY + 0.05)
	scupperStarboard:SetAttribute("Side", "Starboard")
	scupperStarboard:SetAttribute("Kind", "Scupper")

	if root:GetAttribute("TT_HatchesSecured") == nil then
		-- New voyages put to sea battened down: deck water drains overboard
		-- until the crew opens the hatch (severe weather can then downflood).
		root:SetAttribute("TT_HatchesSecured", true)
	end
end

local function buildAttachments(root, dims)
	local L = dims.Length
	local B = dims.Beam
	local H = dims.Height
	local halfL = L * 0.5
	local halfB = B * 0.5
	local probeY = ShipAssemblySetup.resolveProbePlaneY(dims)
	local waterlineY = ShipAssemblySetup.resolveWaterlineLocalY(probeY, dims, nil, H)
	-- Keep resolved values on dims so attributes / handles stay consistent.
	dims.ProbePlaneY = probeY
	dims.WaterlineLocalY = waterlineY
	dims.TargetProbeDepth = ShipAssemblySetup.resolveTargetProbeDepth(probeY, waterlineY)
	local maxSub = ShipAssemblySetup.resolveMaxSubmergence(dims.TargetProbeDepth)
	local dragScale = math.clamp((B * L) / (56 * 18), 0.5, 2.0)

	-- Explicit probe-plane + waterline markers on the root (world-readable).
	makeAttachment(root, "BuoyancyProbePlane", Vector3.new(0, probeY, 0))
	local waterlineAtt = makeAttachment(root, "ShipWaterline", Vector3.new(0, waterlineY, 0))

	buildDeckWaterAttachments(root, dims)

	local probesFolder = Instance.new("Folder")
	probesFolder.Name = "BuoyancyPoints"
	probesFolder.Parent = root

	local probes = {}
	local probesByName = {}
	for _, name in ipairs(PROBE_ORDER) do
		local spec = PROBE_SPEC[name]
		local pos = Vector3.new(spec.x * (halfB * 0.611), probeY, spec.z * L)
		local att = makeAttachment(probesFolder, name, pos)
		att:SetAttribute("AreaWeight", spec.area)
		att:SetAttribute("DragArea", math.clamp(spec.drag * dragScale, 0.6, 2.6))
		att:SetAttribute("MaxSubmergence", maxSub)
		att:SetAttribute("IsBow", spec.bow)
		att:SetAttribute("IsPort", spec.port)
		local probe = {
			name = name,
			attachment = att,
			localPosition = pos,
			areaWeight = spec.area,
			dragArea = math.clamp(spec.drag * dragScale, 0.6, 2.6),
			maxSubmergence = maxSub,
			isBow = spec.bow,
			isPort = spec.port,
		}
		probes[#probes + 1] = probe
		probesByName[name] = probe
	end

	local function ref(name, pos)
		return makeAttachment(root, name, pos)
	end
	local bowRef = ref("BowRef", Vector3.new(0, 0, -halfL))
	local sternRef = ref("SternRef", Vector3.new(0, 0, halfL))
	local refs = {
		BowRef = bowRef,
		SternRef = sternRef,
		BowTransitReference = ref("BowTransitReference", Vector3.new(0, probeY, -halfL * 0.93)),
		SternTransitReference = ref("SternTransitReference", Vector3.new(0, probeY, halfL * 0.93)),
		TopClearance = ref("TopClearance", Vector3.new(0, H, 0)),
		PortClearance = ref("PortClearance", Vector3.new(-halfB, 0, 0)),
		StarboardClearance = ref("StarboardClearance", Vector3.new(halfB, 0, 0)),
		RudderForceReference = ref("RudderForceReference", Vector3.new(0, probeY * 0.55, halfL * 0.89)),
		KeelForceReference = ref("KeelForceReference", Vector3.new(0, probeY * 1.25, 0)),
		SailForceReference = ref("SailForceReference", Vector3.new(0, H * 0.6, 0)),
		ThrustAttachment = ref("ThrustAttachment", Vector3.new(0, probeY * 0.25, 0)),
		BuoyancyProbePlane = root:FindFirstChild("BuoyancyProbePlane"),
		ShipWaterline = waterlineAtt,
	}
	return probes, probesByName, refs, bowRef, sternRef
end

local function buildSeats(root, baseCF, parent, dims)
	local seatsModel = Instance.new("Model")
	seatsModel.Name = "Seats"
	seatsModel.Parent = parent

	local L = dims.Length
	local B = dims.Beam
	local seatY = dims.DeckY + 2.0
	local halfL = L * 0.5
	local specs = {
		{ key = "Helm", name = "HelmSeat", pos = Vector3.new(0, seatY, halfL * 0.75) },
		{ key = "Port", name = "PortSeat", pos = Vector3.new(-B * 0.222, seatY, L * 0.071) },
		{ key = "Starboard", name = "StarboardSeat", pos = Vector3.new(B * 0.222, seatY, L * 0.071) },
		{ key = "Lookout", name = "LookoutSeat", pos = Vector3.new(0, seatY, -L * 0.25) },
	}
	local seats = {}
	for _, spec in ipairs(specs) do
		local seat = Instance.new("Seat")
		seat.Name = spec.name
		seat.Size = Vector3.new(2.2, 0.8, 2.2)
		seat.CFrame = baseCF * CFrame.new(spec.pos)
		seat.Anchored = false
		seat.Massless = true
		seat.CanCollide = false
		-- CanTouch=false: a walking character touching the seat must NOT be
		-- auto-seated; seating only happens via Seat:Sit() (join/respawn/prompt).
		seat.CanTouch = false
		seat.CanQuery = false
		seat.Transparency = 0.35
		seat.Color = Color3.fromRGB(104, 76, 48)
		seat.Material = Enum.Material.Wood
		seat.TopSurface = Enum.SurfaceType.Smooth
		seat.BottomSurface = Enum.SurfaceType.Smooth
		pcall(function()
			seat.CollisionGroup = GROUPS.Decorative
		end)
		seat.Parent = seatsModel
		addWeld(root, seat)
		seats[spec.key] = seat
	end
	return seats, seatsModel
end

local function applyShipAttributes(target, dims, source)
	target:SetAttribute("ShipLength", dims.Length)
	target:SetAttribute("ShipBeam", dims.Beam)
	target:SetAttribute("ShipHeight", dims.Height)
	target:SetAttribute("TargetDraft", dims.TargetDraft)
	target:SetAttribute("ShipProbePlaneY", dims.ProbePlaneY or DEFAULT_PROBE_PLANE_Y)
	target:SetAttribute("TargetProbeDepth", dims.TargetProbeDepth or DEFAULT_TARGET_PROBE_DEPTH)
	target:SetAttribute("ShipWaterlineLocalY", dims.WaterlineLocalY or DEFAULT_WATERLINE_LOCAL_Y)
	target:SetAttribute("ShipDeckY", dims.DeckY or 3.0)
	target:SetAttribute("EnvelopeSource", source)
end

-- Root / model creation --------------------------------------------------------
local function createRoot(model, baseCF, dims, source)
	local root = Instance.new("Part")
	root.Name = "ShipRoot"
	-- Invisible mass carrier. Volume * density 0.3 ~= 1850 RMU so the placeholder
	-- floats at TargetProbeDepth with the calibrated buoyancy patch area (plus
	-- PhysicalKeelBallast, which is included in the deferred AssemblyMass).
	local rootSize = Vector3.new(9.0, 12.0, 57.2)
	root.Size = rootSize
	root.CFrame = baseCF
	root.Transparency = 1
	root.Anchored = false
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = false
	root.CastShadow = false
	root.Massless = false
	pcall(function()
		root.CollisionGroup = GROUPS.ShipCollision
	end)
	if source == "placeholder" then
		pcall(function()
			root.CustomPhysicalProperties = PhysicalProperties.new(0.3, 0.35, 0.15, 1, 1)
		end)
	end
	root.Parent = model
	applyShipAttributes(root, dims, source)
	local massOk, mass = pcall(function()
		return root:GetMass()
	end)
	if massOk and type(mass) == "number" and mass > 0 then
		root:SetAttribute("BaseMass", mass)
	end
	root:SetAttribute("BaseCenterOfMass", root.CFrame.Position)
	return root
end

local function finalizeHandle(model, root, baseCF, ballast)
	pcall(function()
		model.PrimaryPart = root
		model.WorldPivot = baseCF
		model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		root:SetNetworkOwner(nil)
	end)
	-- Deferred measurement once the assembly (including PhysicalKeelBallast) has formed.
	task.defer(function()
		if root.Parent == nil then
			return
		end
		local okMass, assemblyMass = pcall(function()
			return root.AssemblyMass
		end)
		if okMass and type(assemblyMass) == "number" and assemblyMass > 0 then
			root:SetAttribute("BaseMass", assemblyMass)
			root:SetAttribute("ShipAssemblyMass", assemblyMass)
			if model ~= nil then
				model:SetAttribute("BaseMass", assemblyMass)
				model:SetAttribute("ShipAssemblyMass", assemblyMass)
			end
			if ballast ~= nil then
				local okBallastMass, ballastMass = pcall(function()
					return ballast:GetMass()
				end)
				if okBallastMass and type(ballastMass) == "number" and ballastMass > 0 then
					root:SetAttribute("PhysicalKeelBallastMass", ballastMass)
					root:SetAttribute("PhysicalKeelBallastMassFraction", ballastMass / assemblyMass)
					if model ~= nil then
						model:SetAttribute("PhysicalKeelBallastMass", ballastMass)
						model:SetAttribute("PhysicalKeelBallastMassFraction", ballastMass / assemblyMass)
					end
				end
			end
		end
		local okCom, com = pcall(function()
			return root.AssemblyCenterOfMass
		end)
		if okCom and typeof(com) == "Vector3" then
			root:SetAttribute("BaseCenterOfMass", com)
			if model ~= nil then
				model:SetAttribute("BaseCenterOfMass", com)
			end
		end
	end)
end

-- ShipLayout mount integration -------------------------------------------------
-- Resolves Station_* / Prop_* attachments authored on an imported model, or
-- creates runtime root Attachments at ShipLayout.computeLayout(dims) positions
-- so ShipStationService and prop placement can rely on root children.
local layoutModuleCache = nil

local function resolveShipLayoutModule()
	if layoutModuleCache ~= nil then
		return layoutModuleCache
	end
	local okFolder, folderMod = pcall(function()
		local parent = script.Parent
		if parent == nil or parent.Parent == nil then
			return nil
		end
		local folder = parent.Parent:FindFirstChild("GameplayShared")
		local mod = folder and folder:FindFirstChild("ShipLayout")
		if mod == nil then
			return nil
		end
		return require(mod)
	end)
	if okFolder and type(folderMod) == "table" then
		layoutModuleCache = folderMod
		return layoutModuleCache
	end
	local okRel, relMod = pcall(function()
		return require("../gameplay_shared/ShipLayout")
	end)
	if okRel and type(relMod) == "table" then
		layoutModuleCache = relMod
		return layoutModuleCache
	end
	pcall(function()
		local rs = game:GetService("ReplicatedStorage")
		local folder = rs:FindFirstChild("GameplayShared")
		local mod = folder and folder:FindFirstChild("ShipLayout")
		if mod ~= nil then
			local okReq, res = pcall(require, mod)
			if okReq and type(res) == "table" then
				layoutModuleCache = res
			end
		end
	end)
	return layoutModuleCache
end

local function attachmentLocalCFrame(root, rootCF, inst)
	if inst == nil then
		return nil
	end
	if inst:IsA("Attachment") then
		if inst.Parent == root then
			return inst.CFrame
		end
		local ok, wcf = pcall(function()
			return inst.WorldCFrame
		end)
		if ok and wcf ~= nil then
			return rootCF:ToObjectSpace(wcf)
		end
		local parent = inst.Parent
		if parent ~= nil and parent:IsA("BasePart") then
			return rootCF:ToObjectSpace(parent.CFrame * inst.CFrame)
		end
		return rootCF:ToObjectSpace(inst.CFrame)
	elseif inst:IsA("BasePart") then
		return rootCF:ToObjectSpace(inst.CFrame)
	end
	return nil
end

local function isMountMarkerName(name: any): boolean
	if type(name) ~= "string" then
		return false
	end
	local lower = string.lower(name)
	return string.sub(lower, 1, 8) == "station_" or string.sub(lower, 1, 4) == "prop_"
end

-- Capture Station_*/Prop_* markers on the source model before its parts are
-- aligned/reparented, expressed in ship-root local space.
local function captureImportedMounts(model, baseRootCF, rootCF, align)
	local overrides = {}
	local mod = resolveShipLayoutModule()
	if model == nil or mod == nil or type(mod.resolveMountName) ~= "function" then
		return overrides
	end
	local function consider(inst)
		if not (inst:IsA("Attachment") or inst:IsA("BasePart")) then
			return
		end
		if not isMountMarkerName(inst.Name) then
			return
		end
		local resolvedName = mod.resolveMountName(inst.Name)
		if resolvedName == nil or overrides[resolvedName] ~= nil then
			return
		end
		local worldCF = nil
		if inst:IsA("Attachment") then
			local ok, wcf = pcall(function()
				return inst.WorldCFrame
			end)
			if ok and wcf ~= nil then
				worldCF = wcf
			elseif inst.Parent ~= nil and inst.Parent:IsA("BasePart") then
				worldCF = inst.Parent.CFrame * inst.CFrame
			else
				worldCF = inst.CFrame
			end
		else
			worldCF = inst.CFrame
		end
		if worldCF == nil then
			return
		end
		local alignedWorld = baseRootCF * align * baseRootCF:ToObjectSpace(worldCF)
		overrides[resolvedName] = rootCF:ToObjectSpace(alignedWorld)
	end
	if model:IsA("BasePart") or model:IsA("Attachment") then
		consider(model)
	end
	for _, d in ipairs(model:GetDescendants()) do
		consider(d)
	end
	return overrides
end

local function installLayoutAttachments(root, shipModel, visual, dims, importedOverrides)
	local mod = resolveShipLayoutModule()
	local layoutData = nil
	if mod ~= nil and type(mod.computeLayout) == "function" then
		local ok, res = pcall(mod.computeLayout, dims)
		if ok and type(res) == "table" then
			layoutData = res
		end
	end
	local layout = {
		dims = if layoutData ~= nil then layoutData.dims else dims,
		deckY = if layoutData ~= nil then layoutData.deckY else (dims and dims.DeckY) or 3.0,
		stations = {},
		props = {},
		byName = {},
		attachments = {},
		positions = {},
		cframes = {},
		stationPositions = {},
		propPositions = {},
	}
	if mod == nil or layoutData == nil then
		return layout
	end

	local rootCF = root.CFrame
	local existingByName = {}
	local function considerExisting(inst)
		if not (inst:IsA("Attachment") or inst:IsA("BasePart")) then
			return
		end
		if not isMountMarkerName(inst.Name) then
			return
		end
		-- A runtime attachment installed by a previous call must not shadow an
		-- authored marker on the imported visual.
		if inst.Parent == root and inst:IsA("Attachment") and inst:GetAttribute("LayoutRuntime") == true then
			return
		end
		local resolvedName = mod.resolveMountName(inst.Name)
		if resolvedName == nil or existingByName[resolvedName] ~= nil then
			return
		end
		local cf = attachmentLocalCFrame(root, rootCF, inst)
		if cf == nil then
			return
		end
		existingByName[resolvedName] = {
			cframe = cf,
			source = if inst.Parent == root then "root" else "imported",
			instance = inst,
		}
	end
	-- Root attachments win, then visual descendants, then the rest of the ship.
	for _, child in ipairs(root:GetChildren()) do
		considerExisting(child)
	end
	if visual ~= nil then
		for _, d in ipairs(visual:GetDescendants()) do
			considerExisting(d)
		end
	end
	if shipModel ~= nil then
		for _, d in ipairs(shipModel:GetDescendants()) do
			considerExisting(d)
		end
	end

	local overrides = importedOverrides or {}
	local function installKind(kind, ids, baseEntries, store)
		local prefix = if kind == "Station" then "Station_" else "Prop_"
		for _, id in ipairs(ids) do
			local name = prefix .. id
			local overrideCF = overrides[name]
			local existing = existingByName[name]
			local base = if type(baseEntries) == "table" then baseEntries[id] else nil
			local cf = nil
			local source = nil
			if overrideCF ~= nil then
				cf = overrideCF
				source = "imported"
			elseif existing ~= nil then
				cf = existing.cframe
				source = existing.source
			elseif base ~= nil then
				cf = base.cframe
				source = "layout"
			end
			if cf ~= nil then
				local rootAtt = root:FindFirstChild(name)
				if rootAtt == nil or not rootAtt:IsA("Attachment") then
					rootAtt = Instance.new("Attachment")
					rootAtt.Name = name
					rootAtt.Parent = root
				end
				if source == "root" and rootAtt == existing.instance then
					cf = rootAtt.CFrame
				else
					rootAtt.CFrame = cf
					rootAtt:SetAttribute("LayoutRuntime", true)
				end
				rootAtt:SetAttribute("LayoutKey", id)
				rootAtt:SetAttribute("LayoutKind", kind)
				rootAtt:SetAttribute("LayoutSource", source)
				local entry = {
					id = id,
					key = id,
					kind = kind,
					name = name,
					position = cf.Position,
					cframe = cf,
					attachment = rootAtt,
					source = source,
				}
				store[id] = entry
				layout.byName[name] = entry
				layout.attachments[name] = rootAtt
				layout.positions[name] = cf.Position
				layout.cframes[name] = cf
				if kind == "Station" then
					layout.stationPositions[id] = cf.Position
				else
					layout.propPositions[id] = cf.Position
				end
			end
		end
	end

	installKind("Station", layoutData.stationOrder, layoutData.stations, layout.stations)
	installKind("Prop", layoutData.propOrder, layoutData.props, layout.props)
	layout.layoutData = layoutData
	return layout
end

-- Exported for Lune validation and prop-placement consumers.
ShipAssemblySetup.installLayoutAttachments = installLayoutAttachments
ShipAssemblySetup.captureImportedMounts = captureImportedMounts

local function defaultDims()
	local dims = {}
	for k, v in pairs(ShipAssemblySetup.DEFAULT_DIMS) do
		dims[k] = v
	end
	return dims
end

--- Build the procedural medium 4-person sailing ship placeholder.
-- opts: { cframe = CFrame?, parent = Instance?, dims = {Length,Beam,Height,TargetDraft,DeckY}? }
function ShipAssemblySetup.build(workspace, opts)
	opts = opts or {}
	local ws = workspace
	if ws == nil then
		ws = game:GetService("Workspace")
	end
	ShipAssemblySetup.ensureCollisionGroups()
	local old = ws:FindFirstChild("ExistingShip")
	if old ~= nil then
		handleCache[old] = nil
		old:Destroy()
	end

	local dims = defaultDims()
	if opts.dims ~= nil then
		for k, v in pairs(opts.dims) do
			dims[k] = v
		end
	end
	local baseCF = opts.cframe or CFrame.new(0, 0, 0)

	local model = Instance.new("Model")
	model.Name = "ExistingShip"
	local root = createRoot(model, baseCF, dims, "placeholder")

	local visual = Instance.new("Model")
	visual.Name = "Visual"
	visual.Parent = model
	buildPlaceholderVisual(root, baseCF, visual, dims)

	local collision = Instance.new("Model")
	collision.Name = "CollisionProxy"
	collision.Parent = model
	buildCollisionProxy(root, baseCF, collision, dims, true)

	local ballast = buildPhysicalKeelBallast(model, root, baseCF, dims)

	local probes, probesByName, refs, bowRef, sternRef = buildAttachments(root, dims)
	local seats = buildSeats(root, baseCF, model, dims)
	local layout = installLayoutAttachments(root, model, visual, dims)

	applyShipAttributes(root, dims, "placeholder")
	applyShipAttributes(model, dims, "placeholder")
	model.Parent = ws
	finalizeHandle(model, root, baseCF, ballast)

	local handle = {
		model = model,
		root = root,
		visual = visual,
		collision = collision,
		ballast = ballast,
		probes = probes,
		probesByName = probesByName,
		bowRef = bowRef,
		sternRef = sternRef,
		refs = refs,
		seats = seats,
		layout = layout,
		dims = dims,
		source = "placeholder",
	}
	rememberHandle(handle)
	return handle
end

-- Imported visual model auto-fit ----------------------------------------------
local function collectBaseParts(container, out)
	for _, d in ipairs(container:GetDescendants()) do
		if d:IsA("BasePart") then
			out[#out + 1] = d
		end
	end
end

-- Find a named marker (Attachment or BasePart) inside an imported model and
-- return its world CFrame; nil when absent.
local function findMarkerWorldCF(container, name)
	if container == nil then
		return nil
	end
	local function markerCFFrom(inst)
		if inst:IsA("Attachment") then
			local ok, wcf = pcall(function()
				return inst.WorldCFrame
			end)
			if ok and wcf ~= nil and wcf.Position ~= nil then
				return wcf
			end
			local parent = inst.Parent
			if parent ~= nil and parent:IsA("BasePart") then
				return parent.CFrame * inst.CFrame
			end
		elseif inst:IsA("BasePart") then
			return inst.CFrame
		end
		return nil
	end
	if container.Name == name then
		local cf = markerCFFrom(container)
		if cf ~= nil then
			return cf
		end
	end
	for _, d in ipairs(container:GetDescendants()) do
		if d.Name == name then
			local cf = markerCFFrom(d)
			if cf ~= nil then
				return cf
			end
		end
	end
	return nil
end

-- Transform a world CFrame through the imported model's alignment and express
-- its Y in ship-root local space (nested attachment world -> root local).
local function alignedLocalY(baseRootCF, rootCF, align, worldCF)
	local alignedWorld = baseRootCF * align * baseRootCF:ToObjectSpace(worldCF)
	return rootCF:ToObjectSpace(alignedWorld).Position.Y
end

--- Auto-fit `Workspace.ShipVisualModel` into the ExistingShip rig.
-- Returns nil (never errors) when no visual model is present.
function ShipAssemblySetup.attachVisualModel(model, workspace, opts)
	opts = opts or {}
	local ws = workspace
	if ws == nil then
		ws = game:GetService("Workspace")
	end
	if model == nil then
		model = ws:FindFirstChild("ShipVisualModel")
	end
	if model == nil then
		return nil
	end
	if not (model:IsA("Model") or model:IsA("Folder") or model:IsA("BasePart")) then
		return nil
	end
	ShipAssemblySetup.ensureCollisionGroups()

	local okBox, boxCF, boxSize = pcall(function()
		return model:GetBoundingBox()
	end)
	if not okBox or boxCF == nil or boxSize == nil then
		return nil
	end
	if boxSize.X <= 0.01 or boxSize.Y <= 0.01 or boxSize.Z <= 0.01 then
		return nil
	end

	-- Optional per-model fit overrides (used by custom imported ships such as
	-- shipreplacement.glb so deck height, bow direction and podium submergence
	-- can be specified on Workspace.ShipVisualModel without changing gameplay code).
	local attrYaw = model:GetAttribute("AttachYawDegrees")
	local attrDeckY = model:GetAttribute("AttachDeckY")
	local attrProbeY = model:GetAttribute("AttachProbePlaneY")
	local attrWaterlineY = model:GetAttribute("AttachWaterlineLocalY")
	local attrDraft = model:GetAttribute("AttachDraft")

	-- Align the long horizontal axis to ship Z (forward -Z).
	local swapped = boxSize.X > boxSize.Z
	local length = if swapped then boxSize.X else boxSize.Z
	local beam = if swapped then boxSize.Z else boxSize.X
	local height = boxSize.Y
	local align = if finiteNumber(attrYaw)
		then CFrame.Angles(0, math.rad(attrYaw), 0)
		elseif swapped then CFrame.Angles(0, math.rad(90), 0)
		else CFrame.new()

	local boxPos = boxCF.Position
	local lowerCenterY = boxPos.Y - height * 0.5 + height * 0.25
	local rootPos = Vector3.new(boxPos.X, lowerCenterY, boxPos.Z)
	local flatLook = boxCF.LookVector
	flatLook = Vector3.new(flatLook.X, 0, flatLook.Z)
	if flatLook.Magnitude < 1e-4 then
		flatLook = Vector3.new(0, 0, -1)
	else
		flatLook = flatLook.Unit
	end
	local baseRootCF = CFrame.lookAt(rootPos, rootPos + flatLook)
	local rootCF = baseRootCF

	-- Markers are measured before the imported parts are re-parented (their
	-- attachment CFrames then follow the visual). Convert world -> root local.
	local probeMarkerCF = findMarkerWorldCF(model, "BuoyancyProbePlane")
	local probeMarkerY = if probeMarkerCF ~= nil then alignedLocalY(baseRootCF, rootCF, align, probeMarkerCF) else nil
	local waterlineMarkerCF = findMarkerWorldCF(model, "ShipWaterline")
	local waterlineMarkerY = if waterlineMarkerCF ~= nil then alignedLocalY(baseRootCF, rootCF, align, waterlineMarkerCF) else nil

	local probeY = ShipAssemblySetup.resolveProbePlaneY(
		{ ProbePlaneY = (opts.dims and opts.dims.ProbePlaneY) or opts.probePlaneY or attrProbeY },
		probeMarkerY
	)
	local waterlineY = ShipAssemblySetup.resolveWaterlineLocalY(
		probeY,
		{ WaterlineLocalY = (opts.dims and opts.dims.WaterlineLocalY) or opts.waterlineLocalY or attrWaterlineY },
		waterlineMarkerY,
		height
	)
	local targetProbeDepth = ShipAssemblySetup.resolveTargetProbeDepth(probeY, waterlineY)

	local targetDraft = opts.draft
		or (if finiteNumber(attrDraft) then attrDraft else math.clamp(length * 0.0625, 1.5, 10))
	local dims = {
		Length = math.max(length, 8),
		Beam = math.max(beam, 4),
		Height = math.max(height, 6),
		TargetDraft = targetDraft,
		ProbePlaneY = probeY,
		TargetProbeDepth = targetProbeDepth,
		WaterlineLocalY = waterlineY,
		HullBottomY = -height * 0.25, -- bbox bottom relative to the root position
		DeckY = if finiteNumber(attrDeckY) then attrDeckY else math.clamp(height * 0.075, 0.5, 8),
	}

	-- Capture authored Station_*/Prop_* markers before parts move/reparent.
	local importedMounts = captureImportedMounts(model, baseRootCF, rootCF, align)

	-- Collect incoming parts and remember their world CFrames before moving.
	local incoming = {}
	if model:IsA("BasePart") then
		incoming[1] = model
	else
		collectBaseParts(model, incoming)
	end
	if #incoming == 0 then
		return nil
	end
	local worldCFs = {}
	for i, part in ipairs(incoming) do
		worldCFs[i] = part.CFrame
	end

	local old = ws:FindFirstChild("ExistingShip")
	if old ~= nil then
		handleCache[old] = nil
		old:Destroy()
	end

	local shipModel = Instance.new("Model")
	shipModel.Name = "ExistingShip"
	local root = createRoot(shipModel, rootCF, dims, "imported")

	local visual = Instance.new("Model")
	visual.Name = "Visual"
	visual.Parent = shipModel

	-- Rotate imported visual around the new root so an X-long model becomes Z-long
	-- (ship local forward is -Z).  Root itself stays axis-aligned to the ship.
	for i, part in ipairs(incoming) do
		local alignedWorld = baseRootCF * align * baseRootCF:ToObjectSpace(worldCFs[i])
		part.CFrame = alignedWorld
		part.Anchored = false
		part.Massless = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		if part:IsA("MeshPart") then
			pcall(function()
				(part :: any).DoubleSided = true
			end)
		end
		part.Parent = visual
		addWeld(root, part)
	end
	-- Remove now-empty source container if it was a model/folder wrapper.
	if not model:IsA("BasePart") and model.Parent ~= nil then
		local remaining = {}
		for _, c in ipairs(model:GetChildren()) do
			if c:IsA("Model") or c:IsA("Folder") or c:IsA("BasePart") then
				remaining[#remaining + 1] = c
			end
		end
		if #remaining == 0 then
			pcall(function()
				model:Destroy()
			end)
		end
	end

	local collision = Instance.new("Model")
	collision.Name = "CollisionProxy"
	collision.Parent = shipModel
	buildCollisionProxy(root, rootCF, collision, dims, false)

	local ballast = buildPhysicalKeelBallast(shipModel, root, rootCF, dims)

	local probes, probesByName, refs, bowRef, sternRef = buildAttachments(root, dims)
	local seats = buildSeats(root, rootCF, shipModel, dims)
	local layout = installLayoutAttachments(root, shipModel, visual, dims, importedMounts)

	-- Soft warm-white deck lantern fill for imported ships (matches the title
	-- ship lights; restrained so the wood reads without an orange wash).
	local function addWarmShipLight(name: string, position: Vector3, brightness: number, range: number)
		local attachment = Instance.new("Attachment")
		attachment.Name = name
		attachment.Position = position
		attachment.Parent = root
		local light = Instance.new("PointLight")
		light.Name = name .. "Light"
		light.Color = Color3.fromRGB(255, 226, 196)
		light.Brightness = brightness
		light.Range = range
		light.Shadows = false
		light.Enabled = true
		light.Parent = attachment
	end
	addWarmShipLight("ShipWarmLightStern", Vector3.new(0, dims.DeckY + math.max(2.4, dims.Height * 0.08), dims.Length * 0.20), 0.78, 22)
	addWarmShipLight("ShipWarmLightDeck", Vector3.new(0, dims.DeckY + math.max(2.8, dims.Height * 0.10), -dims.Length * 0.04), 0.48, 16)

	applyShipAttributes(root, dims, "imported")
	applyShipAttributes(shipModel, dims, "imported")
	shipModel.Parent = ws
	pcall(function()
		shipModel.WorldPivot = rootCF
	end)
	finalizeHandle(shipModel, root, rootCF, ballast)

	local handle = {
		model = shipModel,
		root = root,
		visual = visual,
		collision = collision,
		ballast = ballast,
		probes = probes,
		probesByName = probesByName,
		bowRef = bowRef,
		sternRef = sternRef,
		refs = refs,
		seats = seats,
		layout = layout,
		dims = dims,
		source = "imported",
	}
	rememberHandle(handle)
	return handle
end

return ShipAssemblySetup
