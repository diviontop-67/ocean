--!nonstrict
--[[
StormWaterfallVfx - layered waterfall VFX rig for the sea-cave tunnel portal.

Built by TunnelEnvironmentServer (or any caller) under Tunnel/WaterfallVfx, or
attached client-side via StormWaterfallVfx.attach(workspace).

Layers (bounded budget, see BUDGET):
  - Faint dark curtain backing panels (5 tall panels + 2 side panels at
    Transparency 0.86-0.90), with scrolling textured Beams and front/back
    Decals carrying the visible waterfall (no opaque blue slab).
  - Cascade Beams: 9 broad main ribbons + 4 source/spill ribbons + 4 edge
    rivulets + 2 mid-ledge streams, each with its own TextureSpeed /
    TextureLength / width / colour / texture (never one giant white beam).
  - Plunge pool: dark local water is built by TunnelEnvironment; this rig adds
    irregular whitewater + foam patches (no permanent bright ring).
  - Pooled ParticleEmitters: dense splash sheet, fine droplets, impact mist,
    rising mist, curtain haze, source spill, 2 side-rivulet sprays, plus one
    shared burst emitter repositioned per event (not created per burst).
  - Subtle backlight from the storm side of the curtain.

Controller API (also exposed as module-level functions forwarding to Client):
  setCascade(on)
  burstBowSplash(pos?)
  burstHullPass()
  setSternClear()
  update(dt)             -- called by client runtime / server caller
  clearEffects()         -- full reset to off
QA hooks:
  RemoteEvent ReplicatedStorage.TunnelWaterfallTrigger (server -> clients)
  BindableEvent ReplicatedStorage.TunnelWaterfallQA (client local tests)
  Attribute Workspace.Tunnel "QA_WaterfallAction" (server dispatches)
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local StormWaterfallVfx = {}
local Controller = {}
Controller.__index = Controller
StormWaterfallVfx.__index = Controller
StormWaterfallVfx.Controller = Controller

-- Uploaded texture IDs (recorded in _asset_ids_tunnel_waterfall.json).
local ASSETS = {
	CurtainA = "rbxassetid://128748976734664",
	CurtainB = "rbxassetid://133705048219148",
	CurtainC = "rbxassetid://78672531776341",
	Whitewater = "rbxassetid://117284275815370",
	Foam = "rbxassetid://86490155283399",
	Mist = "rbxassetid://83004528922399",
	Spray = "rbxassetid://92809445319210",
}
StormWaterfallVfx.Assets = ASSETS

local DEFAULTS = {
	Origin = Vector3.new(-420, 0, 470),
	Length = 200,
	PortalZ = -200,
	SourceZ = -196,
	SourceY = 66,
	PortalHalfWidth = 30,
	PortalHeight = 60,
	PoolY = 0,
	CullFar = 480,
	CullNear = 250,
}
StormWaterfallVfx.Defaults = DEFAULTS

-- Budgeted particle ceilings per emitter (Roblox ParticleEmitter has no
-- MaxParticles property; bounds come from Rate * Lifetime plus Emit caps).
local MAX_PARTICLES = {
	SplashSheet = 55,
	FineDroplets = 55,
	ImpactMist = 18,
	RisingMist = 18,
	CurtainHaze = 14,
	SourceSpill = 18,
	SideSpray_L = 10,
	SideSpray_R = 10,
	BurstSheet = 40,
}
StormWaterfallVfx.MaxParticles = MAX_PARTICLES

local BUDGET = {
	CurtainSheets = 5,
	SidePanels = 2,
	MainBeams = 9,
	SourceBeams = 4,
	SideRivulets = 4,
	MidStreams = 2,
	WhitewaterPatches = 3,
	FoamPatches = 2,
	Emitters = 9,
	PoolParticlesMax = 238,
	Lights = 1,
}
StormWaterfallVfx.Budget = BUDGET

-- Intentional cascade speed bands (Part XXXVIII 38.8.2): main fast lanes
-- 1.0-1.35, side rivulets 0.8-1.1, secondary/mid 0.55-0.9, slow broad 0.3-0.5.
StormWaterfallVfx.LayerSpeeds = {
	FastMin = 1.0,
	FastMax = 1.35,
	RivuletMin = 0.8,
	RivuletMax = 1.1,
	SecondaryMin = 0.55,
	SecondaryMax = 0.9,
	SlowMin = 0.3,
	SlowMax = 0.5,
}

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

local function color3(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local function makeAnchor(parent, baseCF, name, pos, parentFolder)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = Vector3.new(1, 1, 1)
	p.CFrame = baseCF * CFrame.new(pos)
	p.Transparency = 1
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = parentFolder
	return p
end

local function makeAttachment(anchor, name, pos, cframeRot)
	local att = Instance.new("Attachment")
	att.Name = name
	att.Position = pos
	if cframeRot ~= nil then
		att.CFrame = CFrame.new(pos) * cframeRot
	end
	att.Parent = anchor
	return att
end

local function makeRig(options)
	options = options or {}
	local origin = options.origin or DEFAULTS.Origin
	local portalZ = options.portalZ or DEFAULTS.PortalZ
	local sourceZ = options.sourceZ or DEFAULTS.SourceZ
	local sourceY = options.sourceY or DEFAULTS.SourceY
	local poolY = options.poolY or DEFAULTS.PoolY
	local halfW = options.portalHalfWidth or DEFAULTS.PortalHalfWidth
	local portalH = options.portalHeight or DEFAULTS.PortalHeight
	return {
		baseCF = CFrame.new(origin),
		portalZ = portalZ,
		sourceZ = sourceZ,
		sourceY = sourceY,
		poolY = poolY,
		halfW = halfW,
		portalH = portalH,
		-- Water spills from the SourceLedge front lip just inside the portal
		-- plane; the curtain and impact sit at the ocean-facing gate (z=270)
		-- so bow contact and gate crossing stay tightly synchronized.
		lipZ = portalZ + 4.6,
		impactZ = portalZ + 2.4,
	}
end

local function buildSheets(vfx, rig, rng)
	local folder = ensureFolder(vfx, "CurtainSheets")
	local baseCF = rig.baseCF
	local z = rig.lipZ - 0.6
	local height = rig.sourceY - rig.poolY - 2.4
	local cy = rig.poolY + 1.6 + height * 0.5

	local texList = { ASSETS.CurtainA, ASSETS.CurtainB, ASSETS.CurtainA, ASSETS.CurtainC, ASSETS.CurtainB }
	local widths = { 11.5, 10.5, 11.5, 10.5, 11.5 }
	local xs = { -21.5, -10.8, 0, 10.8, 21.5 }
	for i = 1, BUDGET.CurtainSheets do
		local panel = Instance.new("Part")
		panel.Name = "CurtainSheet_" .. tostring(i)
		panel.Anchored = true
		panel.Size = Vector3.new(widths[i] + rng(-1.1, 1.1), height + rng(-3.4, 2.4), 0.35)
		panel.CFrame = baseCF * CFrame.new(xs[i] + rng(-0.7, 0.7), cy + rng(-1.4, 0.9), z - math.abs(xs[i]) * 0.035 + rng(-0.3, 0.3))
			* CFrame.Angles(rng(-0.025, 0.025), rng(-0.05, 0.05), rng(-0.035, 0.035))
		panel.Color = color3(26, 30, 34) -- dark neutral slate backing (was blue-grey 74,95,112)
		panel.Material = Enum.Material.SmoothPlastic
		-- Faint backing only: the scrolling Beams + textured Decals carry the
		-- waterfall read. An opaque-ish blue panel read as a solid slab from
		-- the open ocean.
		panel.Transparency = 0.86 + (i % 2) * 0.04
		panel.TopSurface = Enum.SurfaceType.Smooth
		panel.BottomSurface = Enum.SurfaceType.Smooth
		panel.CanCollide = false
		panel.CanQuery = false
		panel.CanTouch = false
		panel.CastShadow = false
		panel:SetAttribute("BaseTransparency", panel.Transparency)
		panel.Parent = folder
		for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
			local d = Instance.new("Decal")
			d.Name = "CurtainDecal"
			d.Face = face
			d.Texture = texList[i]
			d.Transparency = 0.18 + rng(0, 0.16)
			d:SetAttribute("BaseTransparency", d.Transparency)
			d.Color3 = color3(166, 180, 192)
			d.Parent = panel
		end
	end

	-- Angled side wings following the arch shoulders.
	for i, side in ipairs({ -1, 1 }) do
		local panel = Instance.new("Part")
		panel.Name = "CurtainSide_" .. (if side < 0 then "L" else "R")
		panel.Anchored = true
		panel.Size = Vector3.new(13, height - 8, 0.3)
		panel.CFrame = baseCF * CFrame.new(side * 28.5, cy - 3, z - 1.2) * CFrame.Angles(0, side * -0.24, 0)
		panel.Color = color3(24, 28, 32) -- dark neutral slate backing (was blue-grey 64,84,101)
		panel.Material = Enum.Material.SmoothPlastic
		panel.Transparency = 0.88
		panel.CanCollide = false
		panel.CanQuery = false
		panel.CanTouch = false
		panel.CastShadow = false
		panel:SetAttribute("BaseTransparency", panel.Transparency)
		panel.Parent = folder
		for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
			local d = Instance.new("Decal")
			d.Name = "CurtainDecal"
			d.Face = face
			d.Texture = ASSETS.CurtainB
			d.Transparency = 0.16
			d:SetAttribute("BaseTransparency", d.Transparency)
			d.Color3 = color3(160, 174, 186)
			d.Parent = panel
		end
	end
	return folder
end

local function addBeam(beamsFolder, anchor, name, topPos, botPos, width0, width1, tex, speed, texLen, col, tMid, rotZ, curve)
	local att0 = makeAttachment(anchor, name .. "_Top", topPos, if rotZ then CFrame.Angles(0, 0, rotZ) else nil)
	local att1 = makeAttachment(anchor, name .. "_Bot", botPos, if rotZ then CFrame.Angles(0, 0, rotZ) else nil)
	local b = Instance.new("Beam")
	b.Name = name
	b.Attachment0 = att0
	b.Attachment1 = att1
	b.Texture = tex
	b.TextureSpeed = speed
	b.TextureLength = texLen
	b.TextureMode = Enum.TextureMode.Wrap
	b.Width0 = width0
	b.Width1 = width1
	b.Color = ColorSequence.new(col, col)
	b.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22),
		NumberSequenceKeypoint.new(0.35, tMid),
		NumberSequenceKeypoint.new(0.78, tMid + 0.06),
		NumberSequenceKeypoint.new(1, 0.55),
	})
	b.LightEmission = 0.06
	b.LightInfluence = 0.4
	b.FaceCamera = true
	b.Segments = 6
	b.CurveSize0 = curve or 0
	b.CurveSize1 = -(curve or 0) * 0.6
	b.Enabled = true
	b.Parent = beamsFolder
	return b
end

local function buildBeams(vfx, rig, rng)
	local folder = ensureFolder(vfx, "CascadeBeams")
	local anchor = makeAnchor(folder, rig.baseCF, "BeamAnchor", Vector3.zero, folder)
	local beams = {}

	local topY = rig.sourceY - 0.6
	local botY = rig.poolY + 0.7
	local lipZ = rig.lipZ
	local impactZ = rig.impactZ

	local cols = {
		color3(102, 122, 139),
		color3(88, 110, 127),
		color3(114, 133, 148),
		color3(78, 101, 119),
		color3(96, 117, 134),
	}
	local texs = { ASSETS.CurtainA, ASSETS.CurtainB, ASSETS.CurtainA, ASSETS.CurtainC, ASSETS.CurtainB }

	-- 9 broad main curtain ribbons fanned across the opening (fast 1.0-1.35).
	for i = 1, BUDGET.MainBeams do
		local u = (i - (BUDGET.MainBeams + 1) * 0.5) / ((BUDGET.MainBeams - 1) * 0.5) -- -1..1
		local xTop = u * 23.5 + rng(-0.8, 0.8)
		local xBot = u * 28.5 + rng(-1.2, 1.2)
		local w0 = 5.0 + rng(0, 3.4)
		local w1 = 8.0 + rng(0, 5.0)
		local yTop = topY - rng(0.4, 3.6)
		local zTop = lipZ - 0.2 + rng(-0.5, 0.5)
		local zBot = impactZ + rng(-1.4, 1.8)
		local speed = 1.08 + rng(0, 0.22)
		local texLen = 13 + rng(0, 9)
		local col = cols[(i % #cols) + 1]
		local b = addBeam(
			folder,
			anchor,
			string.format("Cascade_%02d", i),
			Vector3.new(xTop, yTop, zTop),
			Vector3.new(xBot, botY, zBot),
			w0,
			w1,
			texs[(i % #texs) + 1],
			speed,
			texLen,
			col,
			0.10 + rng(0, 0.16),
			rng(-0.05, 0.05),
			rng(-1.5, 1.5)
		)
		beams[#beams + 1] = { beam = b, layer = "main", speed = speed }
	end

	-- Source spill ribbons pouring over the visible ledge lip from above.
	for i = 1, BUDGET.SourceBeams do
		local u = (i - (BUDGET.SourceBeams + 1) * 0.5) / ((BUDGET.SourceBeams - 1) * 0.5)
		local x = u * 18 + rng(-1.2, 1.2)
		local topPos = Vector3.new(x, rig.sourceY + 2.6 + rng(0, 1.0), rig.sourceZ - 1.5 + rng(-0.8, 0.8))
		local botPos = Vector3.new(x * 1.15, topPos.Y - rng(3.4, 4.6), lipZ + rng(0.2, 0.9))
		local b = addBeam(
			folder,
			anchor,
			string.format("SourceSpill_%02d", i),
			topPos,
			botPos,
			4.6 + rng(0, 1.6),
			6.0 + rng(0, 2.0),
			ASSETS.CurtainC,
			0.95 + rng(0, 0.28),
			6 + rng(0, 3),
			color3(118, 136, 150),
			0.16 + rng(0, 0.1),
			rng(-0.04, 0.04),
			0.8
		)
		beams[#beams + 1] = { beam = b, layer = "source", speed = 1.1 }
	end

	-- Edge rivulets breaking off the sides of the curtain.
	for i, side in ipairs({ -1, 1 }) do
		for k = 1, 2 do
			local xTop = side * (26.5 + k * 3.2 + rng(-0.8, 0.8))
			local yTop = rig.sourceY - rng(6, 15)
			local zTop = lipZ + 0.3 + rng(-0.4, 0.4)
			local b = addBeam(
				folder,
				anchor,
				string.format("SideRivulet_%s_%d", if side < 0 then "L" else "R", k),
				Vector3.new(xTop, yTop, zTop),
				Vector3.new(xTop + side * rng(1.2, 3.2), botY - 0.2, impactZ + rng(1.0, 4.0)),
				2.0 + rng(0, 0.9),
				3.4 + rng(0, 1.6),
				ASSETS.CurtainC,
				0.85 + rng(0, 0.22),
				5 + rng(0, 4),
				color3(108, 128, 143),
				0.20 + rng(0, 0.14),
				rng(-0.07, 0.07),
				1.2
			)
			beams[#beams + 1] = { beam = b, layer = "side", speed = 0.95 }
		end
	end

	-- Two broken mid-ledge streams (short, start in mid-air off side rocks).
	for i, side in ipairs({ -1, 1 }) do
		local x = side * (31 + rng(-1, 1))
		local yTop = 30 + rng(-3, 5)
		local b = addBeam(
			folder,
			anchor,
			string.format("MidStream_%s", if side < 0 then "L" else "R"),
			Vector3.new(x, yTop, rig.portalZ + 8 + rng(-1.2, 1.2)),
			Vector3.new(x + side * 1.6, botY, impactZ + rng(1.5, 4.5)),
			1.8 + rng(0, 0.8),
			3.2 + rng(0, 1.2),
			ASSETS.CurtainB,
			0.48 + rng(0, 0.26),
			8 + rng(0, 5),
			color3(86, 108, 125),
			0.26 + rng(0, 0.12),
			rng(-0.06, 0.06),
			1.0
		)
		beams[#beams + 1] = { beam = b, layer = "mid", speed = 0.65 }
	end

	folder:SetAttribute("BeamCount", #beams)
	return folder, beams
end

local function buildPoolFx(vfx, rig, rng)
	local folder = ensureFolder(vfx, "PlungePoolFx")
	local baseCF = rig.baseCF
	local y = rig.poolY

	local function patch(name, x, z, w, d, rotY, tex, partTrans, decalTrans, col)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Size = Vector3.new(w, 0.3, d)
		p.CFrame = baseCF * CFrame.new(x, y + 0.14, z) * CFrame.Angles(0, rotY, 0)
		p.Color = col
		p.Material = Enum.Material.SmoothPlastic
		p.Transparency = partTrans
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Parent = folder
		local decal = Instance.new("Decal")
		decal.Name = "SurfaceDecal"
		decal.Face = Enum.NormalId.Top
		decal.Texture = tex
		decal.Transparency = decalTrans
		decal.Parent = p
		return { part = p, decal = decal, basePart = partTrans, baseDecal = decalTrans, phase = rng(0, 6.28), flash = 0 }
	end

	local patches = {}
	-- Irregular whitewater impact patches (not a ring, not centered perfectly).
	patches[#patches + 1] = patch("Whitewater_Main", 0, rig.impactZ + 0.4, 30, 11.5, 0.06, ASSETS.Whitewater, 0.18, 0.12, color3(186, 197, 205))
	patches[#patches + 1] = patch("Whitewater_SideL", -12.5, rig.impactZ + 2.4, 15, 7.5, -0.26, ASSETS.Whitewater, 0.30, 0.24, color3(172, 185, 195))
	patches[#patches + 1] = patch("Whitewater_SideR", 13.5, rig.impactZ + 3.1, 14, 7.0, 0.34, ASSETS.Whitewater, 0.34, 0.28, color3(172, 185, 195))
	-- Spreading foam patches with gaps (transparent, drifting outward).
	patches[#patches + 1] = patch("Foam_Spread1", -3.5, rig.impactZ + 5.8, 36, 15, 0.05, ASSETS.Foam, 0.62, 0.34, color3(156, 171, 182))
	patches[#patches + 1] = patch("Foam_Spread2", 15.5, rig.impactZ + 9.2, 21, 11, 0.42, ASSETS.Foam, 0.68, 0.46, color3(150, 165, 176))
	folder:SetAttribute("PatchCount", #patches)
	return folder, patches
end

local function makeEmitter(parent, baseCF, name, pos, props)
	local anchor = makeAnchor(parent, baseCF, name .. "_Anchor", pos, parent)
	local att = makeAttachment(anchor, name .. "_Att", Vector3.new(0, 0, 0))
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	for k, v in pairs(props) do
		e[k] = v
	end
	e.Enabled = true
	e.Parent = att
	return { key = name, anchor = anchor, attachment = att, emitter = e, baseRate = props.Rate or 0, curRate = props.Rate or 0 }
end

local function sizeSeq(keys)
	local out = {}
	for _, k in ipairs(keys) do
		out[#out + 1] = NumberSequenceKeypoint.new(k[1], k[2])
	end
	return NumberSequence.new(out)
end

local function transpSeq(keys)
	local out = {}
	for _, k in ipairs(keys) do
		out[#out + 1] = NumberSequenceKeypoint.new(k[1], k[2])
	end
	return NumberSequence.new(out)
end

local function buildEmitters(vfx, rig)
	local folder = ensureFolder(vfx, "Emitters")
	local baseCF = rig.baseCF
	local y = rig.poolY
	local impactZ = rig.impactZ
	local emitters = {}
	local totalMax = 0

	local function add(name, pos, props)
		-- Strip budget bookkeeping from the emitter properties: MaxParticles is
		-- not a Roblox ParticleEmitter property.
		props.MaxParticles = nil
		local item = makeEmitter(folder, baseCF, name, pos, props)
		item.maxParticles = MAX_PARTICLES[name] or 0
		emitters[#emitters + 1] = item
		totalMax += item.maxParticles
		return item
	end

	-- 1. Dense splash sheet at the pool impact.
	add("SplashSheet", Vector3.new(0, y + 1.1, impactZ), {
		Texture = ASSETS.Whitewater,
		Rate = 34,
		Lifetime = NumberRange.new(0.35, 0.8),
		Speed = NumberRange.new(11, 25),
		SpreadAngle = Vector2.new(72, 40),
		Acceleration = Vector3.new(0, -44, 0),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-90, 90),
		Size = sizeSeq({ { 0, 1.3 }, { 0.35, 2.8 }, { 1, 0.5 } }),
		Transparency = transpSeq({ { 0, 0.16 }, { 0.55, 0.42 }, { 1, 1 } }),
		Color = ColorSequence.new(color3(188, 201, 209), color3(214, 222, 227)),
		LightEmission = 0.05,
		LightInfluence = 0.5,
		ZOffset = 0.4,
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward,
		ShapePartial = 1,
	})

	-- 2. Fine airborne droplets.
	add("FineDroplets", Vector3.new(0, y + 1.5, impactZ + 0.6), {
		Texture = ASSETS.Spray,
		Rate = 30,
		Lifetime = NumberRange.new(0.5, 1.1),
		Speed = NumberRange.new(15, 32),
		SpreadAngle = Vector2.new(80, 55),
		Acceleration = Vector3.new(0, -55, 0),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-40, 40),
		Size = sizeSeq({ { 0, 0.55 }, { 0.4, 0.85 }, { 1, 0.2 } }),
		Transparency = transpSeq({ { 0, 0.12 }, { 0.7, 0.5 }, { 1, 1 } }),
		Color = ColorSequence.new(color3(206, 218, 225), color3(228, 234, 238)),
		LightEmission = 0.05,
		LightInfluence = 0.4,
		ZOffset = 0.5,
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward,
		ShapePartial = 1,
	})

	-- 3. Impact mist spreading outward low over the pool.
	add("ImpactMist", Vector3.new(0, y + 3.0, impactZ + 1.0), {
		Texture = ASSETS.Mist,
		Rate = 6,
		Lifetime = NumberRange.new(2.4, 4.0),
		Speed = NumberRange.new(5, 12),
		SpreadAngle = Vector2.new(60, 30),
		Acceleration = Vector3.new(0, -1.2, 0),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-18, 18),
		Size = sizeSeq({ { 0, 7 }, { 0.5, 14 }, { 1, 20 } }),
		Transparency = transpSeq({ { 0, 0.58 }, { 0.5, 0.78 }, { 1, 0.96 } }),
		Color = ColorSequence.new(color3(174, 187, 197), color3(196, 206, 214)),
		LightEmission = 0.03,
		LightInfluence = 0.6,
		ZOffset = 0.2,
	})

	-- 4. Rising mist drifting up the curtain / toward the cave roof.
	add("RisingMist", Vector3.new(0, y + 3.6, impactZ + 4.0), {
		Texture = ASSETS.Mist,
		Rate = 5,
		Lifetime = NumberRange.new(3.4, 5.2),
		Speed = NumberRange.new(2.0, 4.6),
		SpreadAngle = Vector2.new(30, 22),
		Acceleration = Vector3.new(0, 1.1, 0),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-10, 10),
		Size = sizeSeq({ { 0, 9 }, { 0.6, 16 }, { 1, 24 } }),
		Transparency = transpSeq({ { 0, 0.66 }, { 0.5, 0.82 }, { 1, 0.97 } }),
		Color = ColorSequence.new(color3(168, 181, 192), color3(190, 201, 210)),
		LightEmission = 0.02,
		LightInfluence = 0.7,
		ZOffset = 0.2,
	})

	-- 5. Fine haze hanging in front of the curtain.
	add("CurtainHaze", Vector3.new(0, 26, rig.lipZ + 2.5), {
		Texture = ASSETS.Mist,
		Rate = 4,
		Lifetime = NumberRange.new(2.6, 4.2),
		Speed = NumberRange.new(1.0, 2.6),
		SpreadAngle = Vector2.new(140, 40),
		Acceleration = Vector3.new(0, 0.5, 1.2),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-8, 8),
		Size = sizeSeq({ { 0, 11 }, { 0.5, 18 }, { 1, 26 } }),
		Transparency = transpSeq({ { 0, 0.72 }, { 0.5, 0.84 }, { 1, 0.97 } }),
		Color = ColorSequence.new(color3(160, 174, 186), color3(182, 195, 205)),
		LightEmission = 0.02,
		LightInfluence = 0.7,
		ZOffset = 0.1,
	})

	-- 6. Source spill spray over the ledge lip.
	add("SourceSpill", Vector3.new(0, rig.sourceY + 0.5, rig.lipZ - 0.4), {
		Texture = ASSETS.Spray,
		Rate = 8,
		Lifetime = NumberRange.new(0.35, 0.75),
		Speed = NumberRange.new(5, 11),
		SpreadAngle = Vector2.new(45, 30),
		Acceleration = Vector3.new(0, -32, 2),
		Rotation = NumberRange.new(0, 360),
		Size = sizeSeq({ { 0, 0.5 }, { 0.4, 0.85 }, { 1, 0.2 } }),
		Transparency = transpSeq({ { 0, 0.14 }, { 1, 1 } }),
		Color = ColorSequence.new(color3(202, 214, 222), color3(224, 231, 236)),
		LightEmission = 0.05,
		LightInfluence = 0.4,
		ZOffset = 0.5,
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward,
		ShapePartial = 1,
	})

	-- 7 & 8. Side rivulet spray at the left/right splash edges.
	for _, side in ipairs({ -1, 1 }) do
		add(if side < 0 then "SideSpray_L" else "SideSpray_R", Vector3.new(side * 28, y + 1.6, rig.impactZ + 1.8), {
			Texture = ASSETS.Spray,
			Rate = 5,
			Lifetime = NumberRange.new(0.4, 0.9),
			Speed = NumberRange.new(6, 14),
			SpreadAngle = Vector2.new(55, 30),
			Acceleration = Vector3.new(0, -42, 0),
			Rotation = NumberRange.new(0, 360),
			Size = sizeSeq({ { 0, 0.45 }, { 0.4, 0.8 }, { 1, 0.18 } }),
			Transparency = transpSeq({ { 0, 0.16 }, { 1, 1 } }),
			Color = ColorSequence.new(color3(196, 208, 216), color3(220, 228, 233)),
			LightEmission = 0.04,
			LightInfluence = 0.45,
			ZOffset = 0.4,
		})
	end

	-- 9. Shared burst emitter (Rate = 0, repositioned per event; pooled).
	add("BurstSheet", Vector3.new(0, y + 1.4, impactZ), {
		Texture = ASSETS.Whitewater,
		Rate = 0,
		Lifetime = NumberRange.new(0.4, 0.95),
		Speed = NumberRange.new(16, 34),
		SpreadAngle = Vector2.new(70, 42),
		Acceleration = Vector3.new(0, -48, 0),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-100, 100),
		Size = sizeSeq({ { 0, 1.8 }, { 0.35, 4.0 }, { 1, 0.7 } }),
		Transparency = transpSeq({ { 0, 0.08 }, { 0.5, 0.35 }, { 1, 1 } }),
		Color = ColorSequence.new(color3(196, 208, 216), color3(224, 231, 236)),
		LightEmission = 0.08,
		LightInfluence = 0.4,
		ZOffset = 0.6,
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward,
		ShapePartial = 1,
	})

	folder:SetAttribute("EmitterCount", #emitters)
	folder:SetAttribute("PoolParticlesMax", totalMax)
	return folder, emitters, totalMax
end

local function buildBacklight(vfx, rig)
	local folder = ensureFolder(vfx, "Backlight")
	local anchor = makeAnchor(folder, rig.baseCF, "BacklightSource", Vector3.new(0, 34, rig.portalZ - 6), folder)
	local l = Instance.new("PointLight")
	l.Name = "StormBacklight"
	l.Color = color3(168, 188, 204)
	l.Brightness = 2.1
	l.Range = 110
	l.Shadows = false
	l.Parent = anchor
	return l
end

-- Builds the waterfall VFX rig.  `parent` should be the Tunnel model/folder.
function StormWaterfallVfx.build(parent, options)
	if parent == nil then
		parent = Workspace:FindFirstChild("Tunnel") or Workspace
	end
	options = options or {}
	local old = parent:FindFirstChild("WaterfallVfx")
	if old ~= nil then
		old:Destroy()
	end
	local rngState = 77123 + (options.seed or 0)
	local function rng(a, b)
		rngState = (rngState * 48271) % 2147483647
		local u = rngState / 2147483647
		if a ~= nil then
			return a + (b - a) * u
		end
		return u
	end

	local rig = makeRig(options)
	local vfx = Instance.new("Model")
	vfx.Name = "WaterfallVfx"
	vfx.Parent = parent

	local sheets = buildSheets(vfx, rig, rng)
	local beamsFolder, beams = buildBeams(vfx, rig, rng)
	local poolFolder, patches = buildPoolFx(vfx, rig, rng)
	local emittersFolder, emitters, totalMax = buildEmitters(vfx, rig)
	local light = buildBacklight(vfx, rig)

	-- QA attributes.
	vfx:SetAttribute("LayerCount", 5)
	vfx:SetAttribute("CurtainSheets", BUDGET.CurtainSheets + BUDGET.SidePanels)
	vfx:SetAttribute("BeamCount", #beams)
	vfx:SetAttribute("PoolPatches", #patches)
	vfx:SetAttribute("EmitterCount", #emitters)
	vfx:SetAttribute("PoolParticlesMax", totalMax)
	vfx:SetAttribute("CascadeOn", true)
	vfx:SetAttribute("BurstBoost", 0)
	vfx:SetAttribute("SternClearCount", 0)
	vfx:SetAttribute("TunnelOrigin", rig.baseCF.Position)
	vfx:SetAttribute("PortalCFrame", rig.baseCF * CFrame.new(0, 24, rig.portalZ))

	local self = setmetatable({}, StormWaterfallVfx)
	self.Rig = rig
	self.Model = vfx
	self.Sheets = sheets
	self.BeamsFolder = beamsFolder
	self.Beams = beams
	self.PoolFolder = poolFolder
	self.Patches = patches
	self.Emitters = emitters
	self.EmittersFolder = emittersFolder
	self.Backlight = light
	self.CascadeOn = true
	self.Enabled = true
	self.Time = 0
	self.BoostSplash = 0
	self.BoostMist = 0
	self.SternClearedAt = -100
	self.BurstCount = 0
	self.SternClearCount = 0
	self.TotalParticles = totalMax
	self:_applyRates(1, 1, nil)
	return self
end

-- Attaches to an existing built rig (client-side or server-side inspection).
function StormWaterfallVfx.attach(workspace)
	workspace = workspace or Workspace
	local tunnel = workspace:FindFirstChild("Tunnel")
	if tunnel == nil then
		return nil
	end
	local vfx = tunnel:FindFirstChild("WaterfallVfx")
	if vfx == nil then
		return nil
	end
	local self = setmetatable({}, StormWaterfallVfx)
	self.Model = vfx
	self.Sheets = vfx:FindFirstChild("CurtainSheets")
	self.BeamsFolder = vfx:FindFirstChild("CascadeBeams")
	self.PoolFolder = vfx:FindFirstChild("PlungePoolFx")
	self.EmittersFolder = vfx:FindFirstChild("Emitters")
	self.Backlight = nil
	local back = vfx:FindFirstChild("Backlight")
	if back ~= nil then
		for _, d in ipairs(back:GetDescendants()) do
			if d:IsA("PointLight") then
				self.Backlight = d
				break
			end
		end
	end
	self.Beams = {}
	local beamsFolder = self.BeamsFolder
	if beamsFolder ~= nil then
		for _, d in ipairs(beamsFolder:GetChildren()) do
			if d:IsA("Beam") then
				self.Beams[#self.Beams + 1] = { beam = d, layer = "attached", speed = d.TextureSpeed }
			end
		end
	end
	self.Patches = {}
	local poolFolder = self.PoolFolder
	if poolFolder ~= nil then
		for _, d in ipairs(poolFolder:GetChildren()) do
			if d:IsA("BasePart") then
				local decal = d:FindFirstChildOfClass("Decal")
				if decal ~= nil then
					self.Patches[#self.Patches + 1] = {
						part = d,
						decal = decal,
						basePart = d.Transparency,
						baseDecal = decal.Transparency,
						phase = #self.Patches * 1.37,
						flash = 0,
					}
				end
			end
		end
	end
	self.Emitters = {}
	local total = 0
	local emittersFolder = self.EmittersFolder
	if emittersFolder ~= nil then
		for _, d in ipairs(emittersFolder:GetChildren()) do
			if d:IsA("BasePart") then
				local att = d:FindFirstChildOfClass("Attachment")
				local e = if att ~= nil then att:FindFirstChildOfClass("ParticleEmitter") else nil
				if e ~= nil then
					local isBurst = string.find(e.Name, "Burst") ~= nil
					self.Emitters[#self.Emitters + 1] = {
						key = e.Name,
						anchor = d,
						attachment = att,
						emitter = e,
						baseRate = if isBurst then 0 else e.Rate,
						curRate = e.Rate,
					}
					total += MAX_PARTICLES[e.Name] or 0
				end
			end
		end
	end
	self.TotalParticles = total
	local origin = vfx:GetAttribute("TunnelOrigin") or DEFAULTS.Origin
	local portalZ = tunnel:GetAttribute("PortalZ") or DEFAULTS.PortalZ
	self.Rig = {
		baseCF = CFrame.new(origin),
		portalZ = portalZ,
		sourceZ = tunnel:GetAttribute("SourceZ") or DEFAULTS.SourceZ,
		sourceY = tunnel:GetAttribute("SourceY") or DEFAULTS.SourceY,
		poolY = tunnel:GetAttribute("PoolY") or DEFAULTS.PoolY,
		portalCenter = Vector3.new(origin.X, origin.Y + 26, origin.Z + portalZ),
	}
	self.CascadeOn = true
	self.Enabled = true
	self.Time = 0
	self.BoostSplash = 0
	self.BoostMist = 0
	self.SternClearedAt = -100
	self.BurstCount = 0
	self.SternClearCount = 0
	return self
end

function Controller:_portalCenter()
	if self.Rig ~= nil and self.Rig.portalCenter ~= nil then
		return self.Rig.portalCenter
	end
	if self.Model ~= nil then
		local pos = self.Model:GetAttribute("PortalCFrame")
		if typeof(pos) == "CFrame" then
			return pos.Position
		end
	end
	return DEFAULTS.Origin + Vector3.new(0, 26, DEFAULTS.PortalZ)
end

function Controller:_cullScale()
	local cam = Workspace.CurrentCamera
	if cam == nil then
		return 1
	end
	local center = self:_portalCenter()
	local dx = cam.CFrame.Position.X - center.X
	local dy = cam.CFrame.Position.Y - center.Y
	local dz = cam.CFrame.Position.Z - center.Z
	local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
	if dist >= DEFAULTS.CullFar then
		return 0
	elseif dist <= DEFAULTS.CullNear then
		return 1
	end
	local t = (dist - DEFAULTS.CullNear) / (DEFAULTS.CullFar - DEFAULTS.CullNear)
	return 1 - t * 0.85
end

function Controller:_applyRates(cull, pulse, dt)
	local active = self.CascadeOn and self.Enabled
	local splashKey = {
		SplashSheet = true,
		FineDroplets = true,
		SideSpray_L = true,
		SideSpray_R = true,
		SourceSpill = true,
	}
	local mistKey = {
		ImpactMist = true,
		RisingMist = true,
		CurtainHaze = true,
	}
	for i = 1, #self.Emitters do
		local it = self.Emitters[i]
		local target = 0
		if active then
			target = it.baseRate * cull * pulse
			if splashKey[it.key] then
				target += self.BoostSplash * (it.baseRate * 0.9 + 6) * cull
			elseif mistKey[it.key] then
				target += self.BoostMist * (it.baseRate * 0.8 + 1.5) * cull
			end
		end
		if dt ~= nil and dt > 0 then
			it.curRate += (target - it.curRate) * math.clamp(dt * 4.5, 0, 1)
		else
			it.curRate = target
		end
		local e = it.emitter
		if e ~= nil and e.Parent ~= nil then
			if math.abs(e.Rate - it.curRate) > 0.05 then
				e.Rate = it.curRate
			end
			if e.Enabled ~= active then
				e.Enabled = active
			end
		end
	end
end

function Controller:setCascade(on)
	on = on ~= false
	self.CascadeOn = on
	if not on then
		self.BoostSplash = 0
		self.BoostMist = 0
	end
	for i = 1, #self.Beams do
		local b = self.Beams[i].beam
		if b ~= nil and b.Parent ~= nil then
			b.Enabled = on
		end
	end
	if self.Sheets ~= nil then
		for _, d in ipairs(self.Sheets:GetChildren()) do
			if d:IsA("BasePart") then
				for _, ch in ipairs(d:GetChildren()) do
					if ch:IsA("Decal") then
						local base = ch:GetAttribute("BaseTransparency")
						local tOn = if type(base) == "number" then base else 0.16
						ch.Transparency = if on then tOn else 0.86
					end
				end
				local basePart = d:GetAttribute("BaseTransparency")
				local pOn = if type(basePart) == "number" then basePart else 0.88
				d.Transparency = if on then pOn else 0.96
			end
		end
	end
	if self.Backlight ~= nil then
		self.Backlight.Enabled = on
	end
	self:_applyRates(if on then self:_cullScale() else 0, 1, nil)
	if self.Model ~= nil then
		self.Model:SetAttribute("CascadeOn", on)
	end
	return self
end

function Controller:clearEffects()
	self.CascadeOn = false
	self.BoostSplash = 0
	self.BoostMist = 0
	self:setCascade(false)
	for i = 1, #self.Patches do
		local p = self.Patches[i]
		p.flash = 0
		if p.decal ~= nil and p.decal.Parent ~= nil then
			p.decal.Transparency = p.baseDecal
		end
	end
	return self
end

function Controller:_emitBurst(pos, count, speedMul)
	if not self.CascadeOn then
		return
	end
	local baseCF = if self.Rig ~= nil and self.Rig.baseCF ~= nil then self.Rig.baseCF else CFrame.new(DEFAULTS.Origin)
	local poolY = if self.Rig ~= nil and self.Rig.poolY ~= nil then self.Rig.poolY else DEFAULTS.PoolY
	local portalZ = if self.Rig ~= nil and self.Rig.portalZ ~= nil then self.Rig.portalZ else DEFAULTS.PortalZ
	local p = pos
	if typeof(p) ~= "Vector3" then
		p = baseCF * Vector3.new(0, poolY + 1.4, portalZ + 2.4)
	else
		-- Clamp into the curtain band so callers cannot move the shared burst
		-- emitter far from the portal.
		local lx = math.clamp(p.X - baseCF.Position.X, -30, 30)
		local lz = math.clamp(p.Z - baseCF.Position.Z, portalZ - 1, portalZ + 9)
		p = Vector3.new(baseCF.Position.X + lx, baseCF.Position.Y + poolY + 1.4, baseCF.Position.Z + lz)
	end
	for i = 1, #self.Emitters do
		local it = self.Emitters[i]
		if it.key == "BurstSheet" and it.anchor ~= nil then
			it.anchor.CFrame = CFrame.new(p)
			if it.emitter ~= nil and it.emitter.Parent ~= nil then
				it.emitter:Emit(math.clamp(math.floor((count or 24) * (speedMul or 1)), 1, 40))
			end
			break
		end
	end
end

function Controller:_emit(key, n)
	for i = 1, #self.Emitters do
		local it = self.Emitters[i]
		if it.key == key and it.emitter ~= nil and it.emitter.Parent ~= nil then
			it.emitter:Emit(math.max(1, math.floor(n)))
			return
		end
	end
end

function Controller:_flashPatches(amount)
	for i = 1, #self.Patches do
		self.Patches[i].flash = math.max(self.Patches[i].flash, amount)
	end
end

-- Bow touches the curtain: immediate localized splash + spray burst.
function Controller:burstBowSplash(pos)
	if not self.CascadeOn then
		return
	end
	self.BoostSplash = math.max(self.BoostSplash, 0.85)
	self.BoostMist = math.max(self.BoostMist, 0.5)
	self.BurstCount += 1
	self:_emitBurst(pos, 24, 1.0)
	self:_emit("SplashSheet", 10)
	self:_emit("FineDroplets", 14)
	self:_emit("ImpactMist", 2)
	self:_flashPatches(0.55)
	if self.Model ~= nil and self.Model.Parent ~= nil then
		self.Model:SetAttribute("BurstCount", self.BurstCount)
		self.Model:SetAttribute("LastBurst", "Bow")
	end
	return self
end

-- Hull passing through the curtain: wider, stronger burst across impact zone.
function Controller:burstHullPass()
	if not self.CascadeOn then
		return
	end
	self.BoostSplash = math.max(self.BoostSplash, 1.5)
	self.BoostMist = math.max(self.BoostMist, 1.0)
	self.BurstCount += 1
	self:_emitBurst(nil, 38, 1.0)
	self:_emit("SplashSheet", 22)
	self:_emit("FineDroplets", 26)
	self:_emit("ImpactMist", 4)
	self:_emit("RisingMist", 2)
	self:_emit("SideSpray_L", 4)
	self:_emit("SideSpray_R", 4)
	self:_flashPatches(1.0)
	local origin = if self.Rig ~= nil and self.Rig.baseCF ~= nil then self.Rig.baseCF.Position else DEFAULTS.Origin
	local portalX = origin.X
	local portalZ = if self.Rig ~= nil then self.Rig.portalZ else DEFAULTS.PortalZ
	-- Immediate localized secondary burst slightly left/right for a wide pass.
	local y = self:_portalCenter().Y - 24
	self:_emitBurst(Vector3.new(portalX - 9, y, origin.Z + portalZ + 2.4), 14, 1.0)
	self:_emitBurst(Vector3.new(portalX + 9, y, origin.Z + portalZ + 2.4), 14, 1.0)
	if self.Model ~= nil and self.Model.Parent ~= nil then
		self.Model:SetAttribute("BurstCount", self.BurstCount)
		self.Model:SetAttribute("LastBurst", "Hull")
	end
	return self
end

-- Stern has cleared: drop extra emission quickly and let idle baseline resume.
function Controller:setSternClear()
	self.BoostSplash = math.min(self.BoostSplash, 0.18)
	if self.BoostMist > 0.75 then
		self.BoostMist = 0.75
	end
	self.SternClearedAt = self.Time
	self.SternClearCount += 1
	if self.Model ~= nil and self.Model.Parent ~= nil then
		self.Model:SetAttribute("SternClearCount", self.SternClearCount)
		self.Model:SetAttribute("LastBurst", "Stern")
	end
	return self
end

function Controller:update(dt)
	if not self.Enabled then
		return
	end
	dt = math.clamp(dt or 0, 0, 0.25)
	self.Time += dt
	local k = math.exp(-dt * 2.2)
	self.BoostSplash *= k
	self.BoostMist *= k
	if self.BoostSplash < 0.01 then
		self.BoostSplash = 0
	end
	if self.BoostMist < 0.01 then
		self.BoostMist = 0
	end
	local cull = self:_cullScale()
	local pulse = 1 + 0.07 * math.sin(self.Time * 1.3) + 0.045 * math.sin(self.Time * 2.7 + 1.1)
	self:_applyRates(cull, pulse, dt)

	-- Whitewater / foam patches: slow breathing + event flash; never a hard ring.
	for i = 1, #self.Patches do
		local p = self.Patches[i]
		p.flash *= math.exp(-dt * 3.6)
		local breathe = 0.035 * math.sin(self.Time * 0.85 + p.phase)
		if p.decal ~= nil and p.decal.Parent ~= nil then
			local target = math.clamp(p.baseDecal + breathe - p.flash * 0.35, 0, 1)
			p.decal.Transparency = target
		end
	end

	if self.Backlight ~= nil and self.Backlight.Parent ~= nil then
		local targetB = if self.CascadeOn then (2.1 + 0.25 * math.sin(self.Time * 1.7) + self.BoostSplash * 1.8 + self.BoostMist * 0.8) * cull else 0
		self.Backlight.Brightness += (targetB - self.Backlight.Brightness) * math.clamp(dt * 4, 0, 1)
	end

	if self.Model ~= nil and self.Model.Parent ~= nil then
		local cur = self.Model:GetAttribute("BurstBoost") or 0
		local target = math.max(self.BoostSplash, self.BoostMist)
		if math.abs(cur - target) > 0.02 then
			self.Model:SetAttribute("BurstBoost", math.floor(target * 100) / 100)
		end
	end
end

-- Module-level facade forwarding to the attached client controller -------------
StormWaterfallVfx.Client = nil

local function clientController()
	return StormWaterfallVfx.Client
end

function StormWaterfallVfx.setCascade(on)
	local c = clientController()
	if c ~= nil then
		return c:setCascade(on)
	end
	return nil
end

function StormWaterfallVfx.burstBowSplash(pos)
	local c = clientController()
	if c ~= nil then
		return c:burstBowSplash(pos)
	end
	return nil
end

function StormWaterfallVfx.burstHullPass()
	local c = clientController()
	if c ~= nil then
		return c:burstHullPass()
	end
	return nil
end

function StormWaterfallVfx.setSternClear()
	local c = clientController()
	if c ~= nil then
		return c:setSternClear()
	end
	return nil
end

function StormWaterfallVfx.clearEffects()
	local c = clientController()
	if c ~= nil then
		return c:clearEffects()
	end
	return nil
end

function StormWaterfallVfx.update(dt)
	local c = clientController()
	if c ~= nil then
		c:update(dt)
	end
end

-- Client auto-runtime: attaches when Tunnel/WaterfallVfx exists, listens for QA
-- and crossing trigger events, and updates effects on RenderStepped.
local booted = false
local function bootClient()
	if booted or not RunService:IsClient() then
		return
	end
	booted = true
	task.spawn(function()
		local tunnel = Workspace:WaitForChild("Tunnel", 60)
		if tunnel == nil then
			return
		end
		local ctrl = nil
		local tries = 0
		while ctrl == nil and tries < 120 do
			ctrl = StormWaterfallVfx.attach(Workspace)
			if ctrl == nil then
				task.wait(0.5)
			end
			tries += 1
		end
		if ctrl == nil then
			return
		end
		StormWaterfallVfx.Client = ctrl

		local function dispatch(action, pos)
			if type(action) ~= "string" then
				return
			end
			local a = string.lower(action)
			if a == "bow" then
				ctrl:burstBowSplash(pos)
			elseif a == "hull" then
				ctrl:burstHullPass()
			elseif a == "stern" or a == "sternclear" then
				ctrl:setSternClear()
			elseif a == "cancel" or a == "clear" then
				ctrl:clearEffects()
				ctrl:setCascade(true)
			elseif a == "on" then
				ctrl:setCascade(true)
			elseif a == "off" then
				ctrl:setCascade(false)
			end
		end

		local remote = ReplicatedStorage:FindFirstChild("TunnelWaterfallTrigger")
		if remote == nil then
			remote = ReplicatedStorage:WaitForChild("TunnelWaterfallTrigger", 20)
		end
		if remote ~= nil and remote:IsA("RemoteEvent") then
			remote.OnClientEvent:Connect(dispatch)
		end
		tunnel:GetAttributeChangedSignal("QA_WaterfallAction"):Connect(function()
			local act = tunnel:GetAttribute("QA_WaterfallAction")
			if typeof(act) == "string" and act ~= "" then
				dispatch(act, tunnel:GetAttribute("QA_WaterfallPos"))
			end
		end)

		-- Local QA BindableEvent (client-only; e.g. from client command bar).
		local qa = ReplicatedStorage:FindFirstChild("TunnelWaterfallQA")
		if qa == nil then
			qa = Instance.new("BindableEvent")
			qa.Name = "TunnelWaterfallQA"
			qa.Parent = ReplicatedStorage
		end
		qa.Event:Connect(function(action, pos)
			dispatch(action, pos)
		end)

		RunService.RenderStepped:Connect(function(dt)
			ctrl:update(dt)
		end)
	end)
end

if RunService:IsClient() then
	bootClient()
end

return StormWaterfallVfx
