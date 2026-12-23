--!nonstrict
--[[
TunnelEnvironment - configuration + deterministic builder for the natural
coastal sea-cave tunnel (non-ship part: no ship model, buoyancy or crossing
logic lives here).

The cave is authored around a medium reference ship envelope (56 long, 18
beam, 40 mast) with generous clearance:
    ClearWidth  = Beam + 2 * max(4, 20% Beam)   = 18 + 8  = 26  (built >= 34)
    ClearHeight = Mast + max(8, 25% Mast)       = 40 + 10 = 50  (built >= 58)

It lives at a distant dedicated origin so it never disturbs StormIsland,
StormBoat spawn, the menu or the main storm ocean.  Local axes: entrance mouth
at local z = 0 facing +Z, tunnel runs toward -Z, waterfall portal at
local z = -Length.  World position = Origin + local.

Structure produced under Workspace.Tunnel (Model):
  Tunnel/
    VisualShell/        faceted rock-arch chunks, overhangs, ledges, depth haze
    EntranceRim/        chunky rock frame around the ocean-facing mouth
    PortalRim/          rock frame around the waterfall opening
    RockRibs/           broken partial arch ribs protruding inward
    SourceLedge/        high rock shelf + spillway channel lips above portal
    WaterChannel/       dark local plunge pool plane + source channel water
    CollisionProxies/   simple invisible wall/ceiling/portal collision boxes
    CameraMarkers/      invisible camera staging markers with LookAt attributes

The visible shell is non-collidable; only CollisionProxies collide (no ship
crossing/trigger physics is implemented here).
]]

local TunnelEnvironment = {}

local Config = {
	-- Dedicated distant origin (away from StormIsland ~ (30,-26) and boat spawn (-17, 3)).
	Origin = Vector3.new(-420, 4, 420),
	Length = 150, -- local z 0 .. -150
	Seed = 91337,

	-- Reference ship envelope and rule-derived clearances.
	ShipEnvelope = { Length = 56, Beam = 18, MastHeight = 40 },
	ClearWidth = 34,
	ClearHeight = 58,
	SideMargin = 4,
	OverheadMargin = 10,

	-- Cave cross-section (generous compared to the clearance envelope).
	ArchBaseHalfWidth = 42,
	ArchBaseHeight = 76,
	ArchCenterY = 26,
	PortalHalfWidth = 30,
	PortalHeight = 60,

	-- Water / waterfall anchors (local coordinates, relative to Origin).
	WaterY = 0,
	PoolY = 0.35,
	SourceY = 66,
	SourceZ = -146, -- -Length + 4
	PortalZ = -150,
	HazeTransparency = 0.95,
}

TunnelEnvironment.Config = Config

local PALETTE = {
	Upper = {
		Color3.fromRGB(47, 50, 53),
		Color3.fromRGB(57, 60, 62),
		Color3.fromRGB(40, 44, 48),
		Color3.fromRGB(64, 66, 66),
	},
	Lower = {
		Color3.fromRGB(24, 29, 34),
		Color3.fromRGB(20, 25, 30),
		Color3.fromRGB(29, 34, 38),
	},
	Rib = {
		Color3.fromRGB(34, 37, 40),
		Color3.fromRGB(40, 43, 45),
	},
	Wet = Color3.fromRGB(36, 42, 46),
	Moss = { Color3.fromRGB(46, 60, 45), Color3.fromRGB(52, 66, 48) },
	Pool = Color3.fromRGB(8, 17, 24),
	ChannelWater = Color3.fromRGB(42, 58, 70),
	Haze = Color3.fromRGB(38, 50, 60),
}

local function makeRng(seed)
	local s = (seed % 2147483647)
	if s <= 0 then
		s += 2147483646
	end
	return function(a, b)
		s = (s * 48271) % 2147483647
		local u = s / 2147483647
		if a ~= nil then
			return a + (b - a) * u
		end
		return u
	end
end

local function pick(rng, list)
	return list[math.clamp(math.floor(rng() * #list) + 1, 1, #list)]
end

local function ensureFolder(parent, name)
	local f = parent:FindFirstChild(name)
	if f ~= nil then
		f:Destroy()
	end
	f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function makeRock(parent, baseCF, name, size, localCF, color, material, reflect, castShadow)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = baseCF * localCF
	p.Color = color
	p.Material = material or Enum.Material.Slate
	p.Reflectance = reflect or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = castShadow == true
	p.Parent = parent
	return p
end

local function makeProxy(parent, baseCF, name, size, localCF)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = baseCF * localCF
	p.Color = Color3.fromRGB(40, 44, 48)
	p.Material = Enum.Material.SmoothPlastic
	p.Transparency = 1
	p.CanCollide = true
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = parent
	return p
end

-- Irregular horseshoe/arch silhouette at a given local z (negative values run
-- away from the mouth).  Wide dark staging chamber near the entrance, a long
-- uneven middle section, and a slightly wider portal bay at the waterfall.
local function archProfile(z)
	local s = math.clamp(-z / Config.Length, 0, 1)
	local staging = if s < 0.24 then (1 - s / 0.24) else 0
	local portalBay = if s > 0.80 then (s - 0.80) / 0.20 else 0
	local halfW = Config.ArchBaseHalfWidth
		+ 9 * staging * staging
		+ 3.2 * math.sin(s * math.pi * 2.3 + 0.4)
		+ 4.5 * portalBay
	local archH = Config.ArchBaseHeight
		+ 7 * staging
		+ 3.6 * math.sin(s * math.pi * 3.1 + 1.1)
		+ 5 * portalBay
	return halfW, archH
end

local function buildArchRing(shell, baseCF, rng, z, halfW, archH, ringDepth, tag, protrude, skipChance, materialColorBoost)
	local cy = Config.ArchCenterY
	local rx = halfW + 1.5
	local ry = archH - cy
	local function rockColor(y)
		if y < 13 then
			return pick(rng, PALETTE.Lower)
		end
		local c = pick(rng, PALETTE.Upper)
		if materialColorBoost then
			c = Color3.new(math.clamp(c.R * 0.92, 0, 1), math.clamp(c.G * 0.92, 0, 1), math.clamp(c.B * 0.94, 0, 1))
		end
		return c
	end

	-- Side wall chunks (slightly battered, irregular depth/rotation).
	for _, side in ipairs({ -1, 1 }) do
		for i = 0, 2 do
			if rng() > skipChance then
				local y = -3 + i * 12.5 + rng(-1.6, 1.6)
				local extra = rng(-1.5, 2.5) - (protrude or 0)
				local x = side * (halfW + 2.2 + i * 0.8 + extra)
				local size = Vector3.new(15 + rng(-2, 3), 15.5 + rng(-1.5, 2.5), ringDepth * (1.22 + rng(-0.08, 0.12)))
				local cf = CFrame.new(x, y, z + rng(-1.5, 1.5))
					* CFrame.Angles(rng(-0.09, 0.09), rng(-0.12, 0.12), side * rng(-0.10, 0.10) + rng(-0.06, 0.06))
				local isWet = y < 12
				makeRock(
					shell,
					baseCF,
					string.format("%s_Wall_%s_%d", tag, if side < 0 then "L" else "R", i),
					size,
					cf,
					rockColor(y),
					Enum.Material.Slate,
					if isWet then 0.06 else 0.01,
					true
				)
			end
		end
	end

	-- Roof arch chunks along an irregular ellipse; tangent-aligned boxes with
	-- inward jitter so the silhouette reads as a broken natural horseshoe.
	local segs = 10
	local phi0 = 0.10
	local phi1 = math.pi - 0.10
	local step = (phi1 - phi0) / (segs - 1)
	for i = 0, segs - 1 do
		if not (i > 2 and i < segs - 3 and rng() < skipChance) then
			local phi = phi0 + i * step + rng(-0.035, 0.035)
			local sx, sy = math.cos(phi), math.sin(phi)
			local surfaceX = rx * sx
			local surfaceY = cy + ry * sy
			local tangentX = -rx * sy
			local tangentY = ry * sx
			local alpha = math.atan2(tangentY, tangentX)
			local arcStep = step * math.sqrt(tangentX * tangentX + tangentY * tangentY)
			local thick = 15 + rng(-2.5, 3.5)
			-- Slow bulge wave + per-chunk jitter create recesses / overhangs.
			local bulge = 2.2 * math.sin(z * 0.085 + i * 0.9) + rng(-2.2, 2.4)
			if rng() < 0.16 then
				bulge -= rng(3.0, 6.0) -- local overhang into the cave
			end
			local push = if protrude ~= nil then protrude else bulge
			local px = surfaceX + sx * (thick * 0.5 - push)
			local py = surfaceY + sy * (thick * 0.5 - push)
			if py - thick * 0.5 < 60 and math.abs(px) < 20 then
				py += 60 - (py - thick * 0.5) -- never dip into the ship clearance box
			end
			local size = Vector3.new(arcStep * (1.55 + rng(0.0, 0.16)), thick, ringDepth * (1.28 + rng(-0.06, 0.14)))
			local cf = CFrame.new(px + rng(-1, 1), py, z + rng(-1.8, 1.8))
				* CFrame.Angles(rng(-0.07, 0.07), rng(-0.13, 0.13), alpha + rng(-0.07, 0.07))
			makeRock(
				shell,
				baseCF,
				string.format("%s_Arch_%02d", tag, i),
				size,
				cf,
				rockColor(py),
				Enum.Material.Slate,
				if py < 18 then 0.05 else 0.01,
				true
			)
		end
	end
end

local function buildVisualShell(tunnel, baseCF, rng)
	local shell = ensureFolder(tunnel, "VisualShell")
	shell:SetAttribute("Category", "VisualShell")
	shell:SetAttribute("Collidable", false)

	-- Arch rings along the run.
	local z = -5
	local ringIndex = 0
	while z > -Config.Length + 6 do
		local halfW, archH = archProfile(z)
		local ringDepth = 17 + rng(0, 5)
		ringIndex += 1
		buildArchRing(shell, baseCF, rng, z, halfW, archH, ringDepth, string.format("Ring%02d", ringIndex), nil, 0.08, false)
		z -= 13.5 + rng(0, 4.5)
	end

	-- Final portal bay ring framing the waterfall opening plane.
	local pHalfW, pH = archProfile(-Config.Length)
	buildArchRing(shell, baseCF, rng, -Config.Length - 1, pHalfW + 1, pH + 2, 20, "PortalBay", nil, 0.0, true)

	-- Large uneven overhangs / wall ledges (protrude inward but stay outside
	-- the clearance box: inner faces >= 24 from centre).
	local ledges = {
		{ z = -24, side = -1, y = 25, out = 12, w = 26, h = 7, d = 24, roll = 0.10 },
		{ z = -48, side = 1, y = 31, out = 11, w = 22, h = 6, d = 20, roll = -0.12 },
		{ z = -70, side = -1, y = 36, out = 13, w = 18, h = 6, d = 22, roll = 0.06 },
		{ z = -94, side = 1, y = 23, out = 12, w = 28, h = 8, d = 26, roll = 0.08 },
		{ z = -116, side = -1, y = 30, out = 11, w = 20, h = 6, d = 20, roll = -0.09 },
		{ z = -132, side = 1, y = 38, out = 9, w = 18, h = 6, d = 18, roll = 0.12 },
	}
	for i, l in ipairs(ledges) do
		local halfW = archProfile(l.z)
		local x = l.side * (halfW + 2 - l.out * 0.5)
		local cf = CFrame.new(x, l.y, l.z) * CFrame.Angles(rng(-0.06, 0.06), rng(-0.18, 0.18), l.side * l.roll)
		makeRock(
			shell,
			baseCF,
			string.format("Ledge_%02d", i),
			Vector3.new(l.w, l.h, l.d),
			cf,
			pick(rng, PALETTE.Upper),
			Enum.Material.Slate,
			0.02,
			true
		)
	end

	-- High overhead hang (kept above the 58-stud clear ceiling).
	for i, h in ipairs({
		{ x = -10, y = 66, z = -58, w = 22, h = 7, d = 26, roll = 0.08 },
		{ x = 13, y = 68, z = -102, w = 18, h = 6, d = 24, roll = -0.07 },
	}) do
		local cf = CFrame.new(h.x, h.y, h.z) * CFrame.Angles(rng(-0.05, 0.05), rng(-0.16, 0.16), h.roll)
		makeRock(
			shell,
			baseCF,
			string.format("Overhang_%02d", i),
			Vector3.new(h.w, h.h, h.d),
			cf,
			pick(rng, PALETTE.Upper),
			Enum.Material.Slate,
			0.01,
			true
		)
	end

	-- Sparse moss / algae slabs on a few damp ledges and lower wall shelves.
	local mossSpots = {
		{ x = -34, y = 12.5, z = -40, w = 9, h = 1.2, d = 12 },
		{ x = 33, y = 14.5, z = -86, w = 8, h = 1.2, d = 10 },
		{ x = -30, y = 9.0, z = -122, w = 10, h = 1.1, d = 13 },
		{ x = 26, y = 31.5, z = -95, w = 10, h = 1.0, d = 9 },
		{ x = 20, y = 39.0, z = -48, w = 9, h = 1.0, d = 8 },
	}
	for i, m in ipairs(mossSpots) do
		local cf = CFrame.new(m.x, m.y, m.z) * CFrame.Angles(rng(-0.05, 0.05), rng(-0.3, 0.3), rng(-0.04, 0.04))
		makeRock(
			shell,
			baseCF,
			string.format("Moss_%02d", i),
			Vector3.new(m.w, m.h, m.d),
			cf,
			pick(rng, PALETTE.Moss),
			Enum.Material.Slate,
			0,
			false
		)
	end

	-- Subtle local depth haze (dark, translucent; not a global Atmosphere).
	local haze = Instance.new("Part")
	haze.Name = "DepthHaze_Staging"
	haze.Anchored = true
	haze.Size = Vector3.new(64, 46, 32)
	haze.CFrame = baseCF * CFrame.new(0, 23, -16)
	haze.Color = PALETTE.Haze
	haze.Material = Enum.Material.SmoothPlastic
	haze.Transparency = Config.HazeTransparency
	haze.CanCollide = false
	haze.CanQuery = false
	haze.CanTouch = false
	haze.CastShadow = false
	haze.Parent = shell

	local haze2 = Instance.new("Part")
	haze2.Name = "DepthHaze_Portal"
	haze2.Anchored = true
	haze2.Size = Vector3.new(72, 50, 26)
	haze2.CFrame = baseCF * CFrame.new(0, 27, -Config.Length + 14)
	haze2.Color = Color3.fromRGB(52, 66, 78)
	haze2.Material = Enum.Material.SmoothPlastic
	haze2.Transparency = 0.94
	haze2.CanCollide = false
	haze2.CanQuery = false
	haze2.CanTouch = false
	haze2.CastShadow = false
	haze2.Parent = shell

	return shell
end

local function buildEntranceRim(tunnel, baseCF, rng)
	local rim = ensureFolder(tunnel, "EntranceRim")
	rim:SetAttribute("Category", "EntranceRim")
	-- Chunky, uneven mouth frame.  Inner faces stay outside the clearance box
	-- (|x| >= 30 sides, bottom >= 58 top) with low side sills only.
	local specs = {
		{ -45, 4, 6, 19, 30, 24 },
		{ -46, 27, 8, 21, 26, 22 },
		{ 45, 3, 5, 20, 28, 25 },
		{ 47, 25, 7, 22, 28, 21 },
		{ -30, 67, 8, 26, 17, 23 },
		{ -6, 70, 6, 25, 21, 22 },
		{ 20, 68, 7, 26, 19, 24 },
		{ 42, 63, 6, 21, 22, 21 },
	}
	for i, s in ipairs(specs) do
		local y = s[2] + rng(-1.5, 1.5)
		local cf = CFrame.new(s[1] + rng(-1.5, 1.5), y, s[3] + rng(-1.2, 1.2))
			* CFrame.Angles(rng(-0.10, 0.10), rng(-0.22, 0.22), rng(-0.16, 0.16))
		local damp = y < 14
		makeRock(
			rim,
			baseCF,
			string.format("EntranceRim_%02d", i),
			Vector3.new(s[4], s[5], s[6]),
			cf,
			if damp then pick(rng, PALETTE.Lower) else pick(rng, PALETTE.Upper),
			Enum.Material.Slate,
			if damp then 0.07 else 0.01,
			true
		)
	end
	-- Low side sills / shoreline rocks at the mouth (outside the ship lane).
	for i, s in ipairs({
		{ -31, 0.2, 13, 12, 4.5, 14 },
		{ 32, -0.2, 15, 11, 4.0, 15 },
		{ -36, 1.5, 20, 9, 3.2, 10 },
		{ 38, 1.0, 22, 10, 3.0, 11 },
	}) do
		local cf = CFrame.new(s[1], s[2], s[3]) * CFrame.Angles(rng(-0.08, 0.08), rng(-0.3, 0.3), rng(-0.12, 0.12))
		makeRock(
			rim,
			baseCF,
			string.format("MouthSill_%02d", i),
			Vector3.new(s[4], s[5], s[6]),
			cf,
			pick(rng, PALETTE.Lower),
			Enum.Material.Slate,
			0.08,
			true
		)
	end
	return rim
end

local function buildPortalRim(tunnel, baseCF, rng)
	local rim = ensureFolder(tunnel, "PortalRim")
	rim:SetAttribute("Category", "PortalRim")
	local z = Config.PortalZ - 1.5
	local pz = Config.PortalHalfWidth
	local ph = Config.PortalHeight
	-- Side pillars: inner faces at +-PortalHalfWidth (60-wide opening).
	local pillarSpecs = {
		{ -(pz + 11), 16, 22, 34, 20 },
		{ -(pz + 12), 44, 24, 26, 20 },
		{ (pz + 11), 15, 22, 32, 21 },
		{ (pz + 12), 44, 23, 27, 19 },
	}
	for i, s in ipairs(pillarSpecs) do
		local cf = CFrame.new(s[1] + rng(-1, 1), s[2] + rng(-1.5, 1.5), z + rng(-1, 1))
			* CFrame.Angles(rng(-0.06, 0.06), rng(-0.10, 0.10), rng(-0.10, 0.10))
		makeRock(
			rim,
			baseCF,
			string.format("PortalPillar_%02d", i),
			Vector3.new(s[3], s[4], s[5]),
			cf,
			pick(rng, PALETTE.Upper),
			Enum.Material.Slate,
			0.07, -- subtle wet highlight near the waterfall
			true
		)
	end
	-- Top lintel chunks above the opening (bottom >= PortalHeight).
	local lintelY = ph + 11
	for i, x in ipairs({ -34, -11, 12, 34 }) do
		local cf = CFrame.new(x + rng(-1.5, 1.5), lintelY + rng(-0.8, 1.5), z + rng(-1, 1))
			* CFrame.Angles(rng(-0.05, 0.05), rng(-0.08, 0.08), rng(-0.09, 0.09))
		makeRock(
			rim,
			baseCF,
			string.format("PortalLintel_%02d", i),
			Vector3.new(26, 17, 21),
			cf,
			pick(rng, PALETTE.Upper),
			Enum.Material.Slate,
			0.06,
			true
		)
	end
	return rim
end

local function buildRockRibs(tunnel, baseCF, rng)
	local ribs = ensureFolder(tunnel, "RockRibs")
	ribs:SetAttribute("Category", "RockRibs")
	local ribZ = { -36, -74, -110 }
	for r, z in ipairs(ribZ) do
		local halfW, archH = archProfile(z)
		-- Broken partial rib: thicker chunks protruding ~4.5 studs inward,
		-- with a deterministic gap (lower right or upper left) so it reads as
		-- a fractured remnant rather than a complete duplicate arch.
		local gapLo = if r == 2 then 1 else 6
		local gapHi = if r == 2 then 2 else 7
		local function ribColor()
			return pick(rng, PALETTE.Rib)
		end
		for i = 0, 7 do
			if i < gapLo or i > gapHi then
				local phi = 0.16 + i * ((math.pi - 0.32) / 7) + rng(-0.03, 0.03)
				local rx = halfW - 1
				local ry = archH - Config.ArchCenterY - 2
				local sx, sy = math.cos(phi), math.sin(phi)
				local tx, ty = -rx * sy, ry * sx
				local alpha = math.atan2(ty, tx)
				local arc = ((math.pi - 0.32) / 7) * math.sqrt(tx * tx + ty * ty)
				local thick = 8 + rng(-1.5, 2)
				local px = rx * sx + sx * (thick * 0.5 - 4.5)
				local py = Config.ArchCenterY + ry * sy + sy * (thick * 0.5 - 4.5)
				if py - thick * 0.5 < 60 and math.abs(px) < 20 then
					py += 60 - (py - thick * 0.5)
				end
				local cf = CFrame.new(px, py, z + rng(-1.5, 1.5))
					* CFrame.Angles(rng(-0.08, 0.08), rng(-0.1, 0.1), alpha + rng(-0.06, 0.06))
				makeRock(
					ribs,
					baseCF,
					string.format("Rib%d_%02d", r, i),
					Vector3.new(arc * 1.35, thick, 8 + rng(-1.5, 3)),
					cf,
					ribColor(),
					Enum.Material.Slate,
					0.03,
					true
				)
			end
		end
	end
	return ribs
end

local function buildSourceLedge(tunnel, baseCF, rng)
	local ledge = ensureFolder(tunnel, "SourceLedge")
	ledge:SetAttribute("Category", "SourceLedge")
	ledge:SetAttribute("SourceY", Config.SourceY)
	ledge:SetAttribute("SourceZ", Config.SourceZ)

	local sy = Config.SourceY
	local sz = Config.SourceZ
	-- High shelf the waterfall pours from: top surface just below SourceY.
	local function shelf(name, pos, size, rz, rx2, color, refl)
		local cf = CFrame.new(pos[1], pos[2], pos[3]) * CFrame.Angles(rx2 or 0, rng(-0.05, 0.05), rz or 0)
		return makeRock(ledge, baseCF, name, Vector3.new(size[1], size[2], size[3]), cf, color, Enum.Material.Slate, refl or 0.09, true)
	end
	shelf("SourceShelf_Main", { 0, sy - 3.2, sz - 6 }, { 66, 6.4, 20 }, 0, 0.03, PALETTE.Wet, 0.1)
	shelf("SourceShelf_WingL", { -32, sy - 2.2, sz - 7 }, { 24, 7, 22 }, 0.10, 0, pick(rng, PALETTE.Upper), 0.07)
	shelf("SourceShelf_WingR", { 32, sy - 2.4, sz - 7 }, { 24, 7, 22 }, -0.09, 0, pick(rng, PALETTE.Upper), 0.07)
	-- Front lip the water spills over (dark wet, slightly rounded by chunks).
	shelf("SpillLip", { 0, sy - 1.4, sz + 0.5 }, { 56, 3.0, 6.5 }, 0, 0.05, PALETTE.Wet, 0.14)

	-- Channel lips on the shelf (water strip sits between them).
	for _, side in ipairs({ -1, 1 }) do
		shelf(
			string.format("ChannelLip_%s", if side < 0 then "L" else "R"),
			{ side * 15.5, sy + 1.4, sz - 4 },
			{ 5.5, 3.4, 15 },
			side * -0.08,
			0,
			PALETTE.Wet,
			0.11
		)
	end
	-- Back rock wall behind the source shelf up to the cave roof.
	for i, x in ipairs({ -28, -9, 10, 29 }) do
		local cf = CFrame.new(x, sy + 12 + rng(-1, 2), sz - 14 + rng(-1, 1))
			* CFrame.Angles(rng(-0.06, 0.06), rng(-0.08, 0.08), rng(-0.09, 0.09))
		makeRock(
			ledge,
			baseCF,
			string.format("SourceBackRock_%02d", i),
			Vector3.new(24, 24 + rng(-3, 4), 16),
			cf,
			pick(rng, PALETTE.Upper),
			Enum.Material.Slate,
			0.04,
			true
		)
	end
	-- Two flanking cascade guides where side streams split off the shelf.
	for _, side in ipairs({ -1, 1 }) do
		local cf = CFrame.new(side * 30, sy - 6, sz + 2) * CFrame.Angles(0.1, side * 0.2, side * 0.16)
		makeRock(
			ledge,
			baseCF,
			string.format("SideSpillGuide_%s", if side < 0 then "L" else "R"),
			Vector3.new(11, 8, 10),
			cf,
			PALETTE.Wet,
			Enum.Material.Slate,
			0.1,
			true
		)
	end
	return ledge
end

local function buildWaterChannel(tunnel, baseCF)
	local channel = ensureFolder(tunnel, "WaterChannel")
	channel:SetAttribute("Category", "WaterChannel")
	channel:SetAttribute("Collidable", false)

	-- Dark local plunge pool plane inside the cave (kept local to the tunnel).
	local pool = Instance.new("Part")
	pool.Name = "PlungePool"
	pool.Anchored = true
	pool.Size = Vector3.new(84, 0.5, Config.Length + 16)
	pool.CFrame = baseCF * CFrame.new(0, Config.PoolY, -Config.Length * 0.5 + 4)
	pool.Color = PALETTE.Pool
	pool.Material = Enum.Material.Glass
	pool.Transparency = 0.10
	pool.Reflectance = 0.3
	pool.TopSurface = Enum.SurfaceType.Smooth
	pool.BottomSurface = Enum.SurfaceType.Smooth
	pool.CanCollide = false
	pool.CanQuery = false
	pool.CanTouch = false
	pool.CastShadow = false
	pool.Parent = channel

	-- Darker impact basin directly under the curtain (reads as deeper water).
	local basin = Instance.new("Part")
	basin.Name = "ImpactBasin"
	basin.Anchored = true
	basin.Size = Vector3.new(64, 0.4, 22)
	basin.CFrame = baseCF * CFrame.new(0, Config.PoolY + 0.06, Config.PortalZ + 9)
	basin.Color = Color3.fromRGB(5, 12, 18)
	basin.Material = Enum.Material.Glass
	basin.Transparency = 0.06
	basin.Reflectance = 0.36
	basin.CanCollide = false
	basin.CanQuery = false
	basin.CanTouch = false
	basin.CastShadow = false
	basin.Parent = channel

	-- Visible source channel water strip on top of the SourceLedge shelf.
	local sourceWater = Instance.new("Part")
	sourceWater.Name = "SourceChannelWater"
	sourceWater.Anchored = true
	sourceWater.Size = Vector3.new(24, 0.5, 14)
	sourceWater.CFrame = baseCF * CFrame.new(0, Config.SourceY + 0.35, Config.SourceZ - 3.5) * CFrame.Angles(0.045, 0, 0)
	sourceWater.Color = PALETTE.ChannelWater
	sourceWater.Material = Enum.Material.Glass
	sourceWater.Transparency = 0.18
	sourceWater.Reflectance = 0.22
	sourceWater.TopSurface = Enum.SurfaceType.Smooth
	sourceWater.BottomSurface = Enum.SurfaceType.Smooth
	sourceWater.CanCollide = false
	sourceWater.CanQuery = false
	sourceWater.CanTouch = false
	sourceWater.CastShadow = false
	sourceWater.Parent = channel

	-- Shallow side run-off strips at the shelf edges.
	for _, side in ipairs({ -1, 1 }) do
		local strip = Instance.new("Part")
		strip.Name = if side < 0 then "SideChannelWater_L" else "SideChannelWater_R"
		strip.Anchored = true
		strip.Size = Vector3.new(5, 0.4, 11)
		strip.CFrame = baseCF * CFrame.new(side * 24.5, Config.SourceY - 0.4, Config.SourceZ - 2.5) * CFrame.Angles(0.16, 0, side * 0.10)
		strip.Color = PALETTE.ChannelWater
		strip.Material = Enum.Material.Glass
		strip.Transparency = 0.25
		strip.Reflectance = 0.2
		strip.CanCollide = false
		strip.CanQuery = false
		strip.CanTouch = false
		strip.CastShadow = false
		strip.Parent = channel
	end
	return channel
end

local function buildCollisionProxies(tunnel, baseCF)
	local proxies = ensureFolder(tunnel, "CollisionProxies")
	proxies:SetAttribute("Category", "CollisionProxies")
	proxies:SetAttribute("Collidable", true)
	proxies:SetAttribute("ClearWidth", Config.ClearWidth)
	proxies:SetAttribute("ClearHeight", Config.ClearHeight)

	local L = Config.Length
	-- Generous wall proxies at +-38 (inner faces +-34 => 68 clear width).
	makeProxy(proxies, baseCF, "Proxy_WallLeft", Vector3.new(8, 110, L + 22), CFrame.new(-38, 46, -L * 0.5))
	makeProxy(proxies, baseCF, "Proxy_WallRight", Vector3.new(8, 110, L + 22), CFrame.new(38, 46, -L * 0.5))
	-- Ceiling proxy bottom at y = 66 (clear height 66).
	makeProxy(proxies, baseCF, "Proxy_Ceiling", Vector3.new(84, 8, L + 22), CFrame.new(0, 70, -L * 0.5))
	-- Portal frame proxies: opening 60 wide x 60 tall (>= 34 x 58 clear).
	local pz = Config.PortalHalfWidth
	local ph = Config.PortalHeight
	makeProxy(proxies, baseCF, "Proxy_PortalLeft", Vector3.new(16, 100, 10), CFrame.new(-(pz + 8), 46, Config.PortalZ - 2))
	makeProxy(proxies, baseCF, "Proxy_PortalRight", Vector3.new(16, 100, 10), CFrame.new((pz + 8), 46, Config.PortalZ - 2))
	makeProxy(proxies, baseCF, "Proxy_PortalTop", Vector3.new(92, 16, 10), CFrame.new(0, ph + 8, Config.PortalZ - 2))
	-- Back wall beyond the portal, either side of the opening (keeps the ship
	-- from sailing out past the curtain until crossing logic exists).
	makeProxy(proxies, baseCF, "Proxy_PortalBackLeft", Vector3.new(30, 100, 6), CFrame.new(-(pz + 23), 46, Config.PortalZ - 6))
	makeProxy(proxies, baseCF, "Proxy_PortalBackRight", Vector3.new(30, 100, 6), CFrame.new((pz + 23), 46, Config.PortalZ - 6))
	return proxies
end

local function buildCameraMarkers(tunnel, baseCF)
	local markers = ensureFolder(tunnel, "CameraMarkers")
	markers:SetAttribute("Category", "CameraMarkers")
	local L = Config.Length
	local list = {
		{ name = "Camera_Approach", pos = Vector3.new(0, 16, 40), look = Vector3.new(0, 24, -L), fov = 68 },
		{ name = "Camera_EntranceOutside", pos = Vector3.new(0, 26, 88), look = Vector3.new(0, 28, -L), fov = 66 },
		{ name = "Camera_Staging", pos = Vector3.new(0, 18, -16), look = Vector3.new(0, 28, -L), fov = 68 },
		{ name = "Camera_CurtainView", pos = Vector3.new(0, 20, -L + 62), look = Vector3.new(0, 30, -L), fov = 70 },
		{ name = "Camera_SourceLedge", pos = Vector3.new(16, 46, -L + 58), look = Vector3.new(0, Config.SourceY, -L), fov = 62 },
		{ name = "Camera_InsideLowLeft", pos = Vector3.new(-22, 8, -L + 42), look = Vector3.new(0, 32, -L), fov = 72 },
		{ name = "Camera_PortalSide", pos = Vector3.new(34, 22, -L + 26), look = Vector3.new(0, 26, -L), fov = 66 },
	}
	for _, m in ipairs(list) do
		local p = Instance.new("Part")
		p.Name = m.name
		p.Anchored = true
		p.Size = Vector3.new(1, 1, 1)
		p.CFrame = baseCF * CFrame.new(m.pos)
		p.Transparency = 1
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Parent = markers
		p:SetAttribute("LookAt", baseCF:PointToWorldSpace(m.look))
		p:SetAttribute("LocalPosition", m.pos)
		p:SetAttribute("LocalLookAt", m.look)
		p:SetAttribute("Fov", m.fov)
	end
	return markers
end

-- Builds the whole tunnel under `workspace` (default Workspace).
-- Returns info = { model, origin, cframe, config, portalCF, sourceCF, poolY }.
function TunnelEnvironment.build(workspace, options)
	options = options or {}
	local cfg = Config
	local origin = options.origin or cfg.Origin
	local length = options.length or cfg.Length
	local seed = options.seed or cfg.Seed
	local baseCF = CFrame.new(origin)
	local rng = makeRng(seed)

	if workspace == nil then
		workspace = game:GetService("Workspace")
	end
	local old = workspace:FindFirstChild("Tunnel")
	if old ~= nil then
		old:Destroy()
	end

	local tunnel = Instance.new("Model")
	tunnel.Name = "Tunnel"

	buildVisualShell(tunnel, baseCF, rng)
	buildEntranceRim(tunnel, baseCF, rng)
	buildPortalRim(tunnel, baseCF, rng)
	buildRockRibs(tunnel, baseCF, rng)
	buildSourceLedge(tunnel, baseCF, rng)
	buildWaterChannel(tunnel, baseCF)
	buildCollisionProxies(tunnel, baseCF)
	buildCameraMarkers(tunnel, baseCF)

	-- QA attributes on the model root.
	local ship = cfg.ShipEnvelope
	local sideMargin = math.max(cfg.SideMargin, ship.Beam * 0.20)
	local overheadMargin = math.max(cfg.OverheadMargin, ship.MastHeight * 0.25)
	tunnel:SetAttribute("TunnelOrigin", origin)
	tunnel:SetAttribute("TunnelLength", length)
	tunnel:SetAttribute("TunnelAxis", "-Z")
	tunnel:SetAttribute("ShipEnvelopeLength", ship.Length)
	tunnel:SetAttribute("ShipEnvelopeBeam", ship.Beam)
	tunnel:SetAttribute("ShipEnvelopeMast", ship.MastHeight)
	tunnel:SetAttribute("RequiredClearWidth", ship.Beam + 2 * sideMargin)
	tunnel:SetAttribute("RequiredClearHeight", ship.MastHeight + overheadMargin)
	tunnel:SetAttribute("TunnelClearWidth", cfg.ClearWidth)
	tunnel:SetAttribute("TunnelClearHeight", cfg.ClearHeight)
	tunnel:SetAttribute("PortalHalfWidth", cfg.PortalHalfWidth)
	tunnel:SetAttribute("PortalHeight", cfg.PortalHeight)
	tunnel:SetAttribute("SourceY", cfg.SourceY)
	tunnel:SetAttribute("SourceZ", cfg.SourceZ)
	tunnel:SetAttribute("PortalZ", cfg.PortalZ)
	tunnel:SetAttribute("WaterY", cfg.WaterY)
	tunnel:SetAttribute("PoolY", cfg.PoolY)
	tunnel:SetAttribute("CaveForm", "irregular horseshoe arch with staging chamber, broken rock ribs, overhangs, source ledge and waterfall bay")
	local partCount = 0
	for _, d in ipairs(tunnel:GetDescendants()) do
		if d:IsA("BasePart") then
			partCount += 1
		end
	end
	tunnel:SetAttribute("QaPartCount", partCount)
	tunnel:SetAttribute("QaFolderNames", "VisualShell,EntranceRim,PortalRim,RockRibs,SourceLedge,WaterChannel,CollisionProxies,CameraMarkers")
	tunnel:SetAttribute("QA_LensAction", "")
	tunnel:SetAttribute("QA_WaterfallAction", "")

	tunnel.Parent = workspace

	-- Local cave lighting (subtle; global Atmosphere stays with weather director).
	local lights = Instance.new("Folder")
	lights.Name = "CaveLights"
	lights.Parent = tunnel
	local function addLight(name, localPos, color, brightness, range)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Size = Vector3.new(1, 1, 1)
		p.CFrame = baseCF * CFrame.new(localPos)
		p.Transparency = 1
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Parent = lights
		local l = Instance.new("PointLight")
		l.Name = "Light"
		l.Color = color
		l.Brightness = brightness
		l.Range = range
		l.Shadows = false
		l.Parent = p
		return l
	end
	addLight("Light_Staging", Vector3.new(0, 34, -12), Color3.fromRGB(110, 132, 150), 0.55, 70)
	addLight("Light_PortalBounce", Vector3.new(0, 42, -Config.Length + 22), Color3.fromRGB(150, 172, 188), 1.35, 100)
	addLight("Light_SourceLedge", Vector3.new(0, Config.SourceY + 4, Config.SourceZ - 2), Color3.fromRGB(140, 162, 178), 0.9, 55)

	return {
		model = tunnel,
		origin = origin,
		cframe = baseCF,
		config = cfg,
		portalCF = baseCF * CFrame.new(0, 0, cfg.PortalZ),
		sourceCF = baseCF * CFrame.new(0, cfg.SourceY, cfg.SourceZ),
		poolY = origin.Y + cfg.PoolY,
	}
end

return TunnelEnvironment
